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
class DurableIsolationIT {
    @Autowired DurableAccess access;
    @Autowired JdbcTemplate db;
    @Autowired PlatformTransactionManager manager;

    private static UUID id(int n) { return new UUID(0, Long.parseLong(Integer.toString(n), 16)); }
    private static Actor actor(int u, int m) { return new Actor(id(u), id(m)); }

    private void context(Actor actor) {
        db.queryForMap("select set_config('concord.actor',?,true), set_config('concord.membership',?,true) as m",
            actor.user().toString(), actor.membership().toString());
    }

    private void denied(Runnable action) {
        var ex = assertThrows(DataAccessException.class, action::run);
        var cause = assertInstanceOf(java.sql.SQLException.class, ex.getMostSpecificCause());
        assertEquals("42501", cause.getSQLState());
    }

    @Test void overlappingBuyersAndAllOwners() {
        var a = access.agreements(actor(1,21));
        var b = access.agreements(actor(1,22));
        assertEquals(100, a.size());
        assertEquals(50, b.size());
        assertTrue(java.util.Collections.disjoint(a,b));
        assertTrue(access.agreements(actor(2001,21)).isEmpty());
        for (int i = 1; i <= 100; i++) {
            var owner = actor(2000+i,3000+i);
            var own = i <= 50 ? List.of(id(10000+i),id(10100+i)) : List.of(id(10000+i));
            assertEquals(own, access.agreements(owner));
            assertEquals(1000L+i, access.drafts(owner,id(11000+i)).getFirst().actualMinor());
            assertTrue(access.drafts(owner,id(11000+i%100+1)).isEmpty());
        }
    }

    @Test void buyerOnlyReview() {
        var buyer = actor(1,21);
        for (var outsider : List.of(actor(1,22), actor(2001,3001), actor(7001,8001))) {
            assertThrows(DurableAccess.Denied.class, () ->
                access.review(outsider,id(11001),1,Dinner.Verdict.ACCEPTED,null));
        }
        access.review(buyer,id(11001),1,Dinner.Verdict.DISPUTED,"Check quantity");
        new TransactionTemplate(manager).executeWithoutResult(s -> {
            context(actor(2001,3001));
            assertEquals("DISPUTED",db.queryForObject("select verdict from draft_review where session_id=?",
                String.class,id(11001)));
        });
    }

    @Test void databaseEnforcesScopeWithoutServiceFilters() {
        var tx = new TransactionTemplate(manager);
        tx.executeWithoutResult(s -> {
            context(actor(2002,3002));
            assertEquals(List.of(id(10002),id(10102)),db.queryForList("select id from agreement order by id",UUID.class));
            assertEquals(2,db.queryForList("select session_id from delivery_line",UUID.class).size());
            assertTrue(db.queryForList("select actual_minor from statement_draft where session_id=?",id(11001)).isEmpty());
        });
        for (var outsider : List.of(actor(1,22),actor(2002,3002),actor(7002,8002))) {
            denied(() -> tx.executeWithoutResult(s -> {
                context(outsider);
                db.update("""
                    insert into draft_review(session_id,version,agreement_id,reviewer,verdict)
                    values (?,1,?,?,'ACCEPTED')
                    """,id(11002),id(10002),id(12002));
            }));
        }
        denied(() -> db.queryForList("select user_id from revision_acceptance"));
        denied(() -> db.queryForList("select id from membership"));
        denied(() -> db.update("update agreement set state='closed'"));
    }

    @Test void singleConnectionIsCleanAfterCommitAndRollback() {
        var tx = new TransactionTemplate(manager);
        int pid = db.queryForObject("select pg_backend_pid()",Integer.class);
        for (boolean rollback : List.of(false,true)) {
            tx.executeWithoutResult(s -> {
                context(actor(7001,8001));
                assertEquals(pid,db.queryForObject("select pg_backend_pid()",Integer.class));
                assertTrue(db.queryForList("select revision from agreement_revision").isEmpty());
                assertTrue(db.queryForList("select id from agreement").isEmpty());
                assertEquals(List.of(id(11001),id(11101)),db.queryForList(
                    "select session_id from statement_draft order by session_id",UUID.class));
                if (rollback) s.setRollbackOnly();
            });
            assertEquals(pid,db.queryForObject("select pg_backend_pid()",Integer.class));
            assertTrue(db.queryForObject("""
                select nullif(current_setting('concord.actor',true),'') is null
                   and nullif(current_setting('concord.membership',true),'') is null
                   and not exists(select session_id from statement_draft)
                """,Boolean.class));
        }
    }
}
