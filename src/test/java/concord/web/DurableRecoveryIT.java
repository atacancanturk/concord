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

    @Test void revokedAndIndependentMemberships() {
        var revoked = actor(1,21);
        assertTrue(access.agreements(revoked).isEmpty());
        assertTrue(access.drafts(revoked,id(11003)).isEmpty());
        assertThrows(DurableAccess.Denied.class, () ->
            access.review(revoked,id(11003),1,Dinner.Verdict.ACCEPTED,null));
        var active = actor(1,22);
        assertEquals(50,access.agreements(active).size());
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
