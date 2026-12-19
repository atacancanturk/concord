package concord.web;

import concord.Dinner;
import java.util.List;
import java.util.Objects;
import java.util.UUID;
import java.util.function.Supplier;
import org.springframework.context.annotation.Profile;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

/** Internal durable operations. Identity must come from trusted session resolution. */
@Service
@Profile("durable")
class DurableAccess {
    record Actor(UUID user, UUID membership) {
        Actor {
            Objects.requireNonNull(user);
            Objects.requireNonNull(membership);
        }
    }
    record Draft(UUID session, int version, long actualMinor) {}
    static class Denied extends RuntimeException {}

    private final JdbcTemplate db;
    private final TransactionTemplate tx;

    DurableAccess(JdbcTemplate db, PlatformTransactionManager manager) {
        this.db = db;
        tx = new TransactionTemplate(manager);
        tx.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    private <T> T scoped(Actor actor, Supplier<T> work) {
        return tx.execute(status -> {
            db.queryForMap("""
                select set_config('concord.actor', ?, true),
                       set_config('concord.membership', ?, true) as selected
                """, actor.user().toString(), actor.membership().toString());
            return work.get();
        });
    }

    List<UUID> agreements(Actor actor) {
        return scoped(actor, () -> db.queryForList("""
            select id from agreement where id in
                (select deal from actor_scope() where capability in ('owner','organizer','representative'))
            order by id
            """, UUID.class));
    }

    List<Draft> drafts(Actor actor, UUID session) {
        return scoped(actor, () -> db.query("""
            select session_id,version,actual_minor from statement_draft
            where session_id = ? and session_id in
                (select dinner from actor_scope() where capability in ('cashier','owner','representative'))
            order by version
            """, (rows, index) -> new Draft(rows.getObject(1, UUID.class), rows.getInt(2), rows.getLong(3)), session));
    }

    void review(Actor actor, UUID session, int version, Dinner.Verdict verdict, String reason) {
        Objects.requireNonNull(verdict);
        if (version < 1 || (verdict != Dinner.Verdict.ACCEPTED && (reason == null || reason.isBlank()))) {
            throw new IllegalArgumentException("Version and reason required");
        }
        scoped(actor, () -> {
            var delegates = db.queryForList("""
                select deal, delegate_id from actor_scope()
                where dinner = ? and capability = 'representative'
                """, session);
            if (delegates.size() != 1) throw new Denied();
            var delegate = delegates.getFirst();
            db.update("""
                insert into draft_review(session_id,version,agreement_id,reviewer,verdict,reason)
                values (?,?,?,?,?,?)
                """, session, version, delegate.get("deal"), delegate.get("delegate_id"), verdict.name(), reason);
            return null;
        });
    }
}
