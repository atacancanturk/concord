package concord.web;

import concord.Dinner;
import concord.web.DurableAccess.Actor;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.NONE,
    properties = "spring.datasource.hikari.maximum-pool-size=1")
@ActiveProfiles("durable")
class DurableRecoveryIT {
    @Autowired DurableAccess access;
    @Autowired JdbcTemplate db;
    @Autowired PlatformTransactionManager manager;

    private static UUID id(int n) { return new UUID(0, Long.parseLong(Integer.toString(n),16)); }
    private static Actor actor(int user, int membership) { return new Actor(id(user),id(membership)); }

    @Test void restoredStatementsKeepOriginalLinesAndReviewVisibility() {
        var meal = id(11144);
        var buyer = actor(1,22);
        var owner = actor(2044,3044);
        var cashier = actor(7044,8044);
        assertEquals(List.of(49000000L,48000000L,48500000L),
            access.drafts(buyer,meal).stream().map(DurableAccess.Draft::actualMinor).toList());
        var first = access.statement(buyer,meal,1).orElseThrow();
        assertEquals("DISPUTED",first.status());
        assertNull(first.lines().getFirst().correctionReason());
        assertEquals("Check menu price",access.statement(owner,meal,1).orElseThrow().reviewReason());
        assertNull(access.statement(cashier,meal,1).orElseThrow().reviewReason());
        assertEquals("ACCEPTED",access.statement(buyer,meal,3).orElseThrow().status());
        assertTrue(access.statement(actor(1,21),meal,1).isEmpty());
        assertTrue(access.statement(buyer,id(11143),1).orElseThrow().lines().stream()
            .anyMatch(DurableAccess.StatementLine::priorApprovalException));
    }

    @Test void restoredDecisionsAndReceiptsCannotBeReplayedAsNewWork() {
        var buyer = actor(1,22);
        var meal = id(11145);
        var n = access.notices(buyer,meal).getFirst();
        assertEquals("APPROVED",n.status());
        assertTrue(n.received());
        assertEquals(2,n.attempts());
        assertEquals(DurableAccess.Dispatch.SKIPPED,access.dispatch(buyer,meal,n.id(),key -> fail()));
        assertFalse(access.fulfill(actor(7045,8045),meal,"extra"));
        assertEquals(1145,access.balance(buyer,meal).actual());
        assertEquals("LATE_REVIEW",access.notices(buyer,id(11147)).getFirst().status());
        assertEquals("DENIED",access.notices(buyer,id(11148)).getFirst().status());
        assertTrue(access.notices(actor(1,21),meal).isEmpty());
    }

    @Test void replayAfterCloseAndRestore() {
        var staff = actor(7050,8050);
        var meal = id(11150);
        var served = new Dinner.Item("served",3,50,true);
        assertEquals(new DurableAccess.Receipt(2,150,1150,false,true),
            access.order(staff,meal,served,"MEAL"));
        assertEquals(1150,access.drafts(staff,meal).getFirst().actualMinor());
        var denied = assertThrows(DataAccessException.class, () ->
            access.order(actor(7001,8001),id(11001),served,"MEAL"));
        assertEquals("42501",assertInstanceOf(java.sql.SQLException.class,denied.getMostSpecificCause()).getSQLState());
    }

    @Test void revokedAndIndependentMemberships() {
        var revoked = actor(1,21);
        assertTrue(access.agreements(revoked).isEmpty());
        assertTrue(access.drafts(revoked,id(11003)).isEmpty());
        assertThrows(DurableAccess.Denied.class, () ->
            access.review(revoked,id(11003),1,Dinner.Verdict.ACCEPTED,null));
        var active = actor(1,22);
        assertEquals(50,access.agreements(active).size());
        var restored = access.terms(active,id(10150),2).orElseThrow();
        assertEquals(180,restored.plannedCount());
        assertEquals(id(12150),restored.decisionContact());
        assertEquals(200,access.terms(active,id(10150),1).orElseThrow().plannedCount());
        assertTrue(access.terms(actor(1,21),id(10150),2).isEmpty());
        assertEquals(1101L,access.drafts(active,id(11101)).getFirst().actualMinor());
        assertTrue(access.drafts(active,id(11001)).isEmpty());
    }

    @Test void ownersAndCashiersKeepOnlyAssignedRecords() {
        assertTrue(access.agreements(actor(2001,3001)).isEmpty());
        assertEquals(List.of(id(10002),id(10102)),access.agreements(actor(2002,3002)));
        assertTrue(access.drafts(actor(2002,3002),id(11003)).isEmpty());
        assertTrue(access.drafts(actor(7001,8001),id(11001)).isEmpty());
        assertEquals(1101L,access.drafts(actor(7001,8001),id(11101)).getFirst().actualMinor());
        assertTrue(db.queryForList("select id from agreement").isEmpty());
    }

    @Test void permittedWriteRollsBackAndForeignWriteIsDenied() {
        var tx = new TransactionTemplate(manager);
        tx.executeWithoutResult(status -> {
            context(1,22);
            assertEquals(1,insertReview());
            status.setRollbackOnly();
        });
        var error = assertThrows(DataAccessException.class, () -> tx.executeWithoutResult(status -> {
            context(2002,3002);
            insertReview();
        }));
        assertEquals("42501",assertInstanceOf(java.sql.SQLException.class,error.getMostSpecificCause()).getSQLState());
        assertTrue(db.queryForList("select session_id from draft_review").isEmpty());
    }

    private void context(int user, int membership) {
        db.queryForMap("select set_config('concord.actor',?,true),set_config('concord.membership',?,true) as m",
            id(user).toString(),id(membership).toString());
    }

    private int insertReview() {
        return db.update("""
            insert into draft_review(session_id,version,agreement_id,reviewer,verdict)
            values (?,1,?,?,'ACCEPTED')
            """,id(11101),id(10101),id(12101));
    }
}
