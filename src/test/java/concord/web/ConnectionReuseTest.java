package concord.web;

import concord.SpendingPolicy;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(properties = {
    "concord.delivery.enabled=false",
    "spring.datasource.hikari.maximum-pool-size=1"
})
class ConnectionReuseTest {
    @Autowired JdbcTemplate db;
    @Autowired Bookings bookings;
    @Autowired PlatformTransactionManager manager;

    @Test void reusedConnectionForgetsActorAfterCommitAndRollback() {
        var policy = new SpendingPolicy(50_000_000, SpendingPolicy.Mode.REQUIRE_PRIOR_APPROVAL);
        var id = (UUID) bookings.propose("buyer1", "venue1", policy).get("id");
        var tx = new TransactionTemplate(manager);
        tx.executeWithoutResult(status -> {
            bookings.apply("buyer1", id, null, s -> s.view());
            db.update("insert into notice(booking_id,reference) values (?,?)", id, "extra");
        });

        for (boolean rollback : List.of(false,true)) {
            var pid = tx.execute(status -> {
                bookings.apply("buyer1",id,null,s -> s.view());
                assertEquals(1,db.queryForObject("select count(*) from notice where booking_id=?",Integer.class,id));
                if (rollback) status.setRollbackOnly();
                return db.queryForObject("select pg_backend_pid()",Integer.class);
            });
            tx.executeWithoutResult(status -> {
                assertEquals(pid,db.queryForObject("select pg_backend_pid()",Integer.class));
                assertTrue(db.queryForObject("select nullif(current_setting('concord.actor',true),'') is null",Boolean.class));
                assertEquals(0,db.queryForObject("select count(*) from booking",Integer.class));
                assertEquals(0,db.queryForObject("select count(*) from notice",Integer.class));
                assertThrows(Bookings.Missing.class, () -> bookings.apply("buyer2",id,null,s -> s.view()));
                assertEquals(0,db.queryForObject("select count(*) from notice where booking_id=?",Integer.class,id));
                status.setRollbackOnly();
            });
        }
    }
}
