package concord.web;

import concord.AgreementTerms;
import concord.SpendingPolicy;
import java.sql.Timestamp;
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
    record Receipt(int revision, long amountMinor, long projectedMinor, boolean held,
                   boolean priorApprovalException) {}

    record Draft(UUID session, int version, long actualMinor) {}
    static class Denied extends RuntimeException {}

    private final JdbcTemplate db;
    private final TransactionTemplate tx;

    DurableAccess(JdbcTemplate db, PlatformTransactionManager manager) {
        this.db = db;
        tx = new TransactionTemplate(manager);
        tx.setIsolationLevel(TransactionDefinition.ISOLATION_READ_COMMITTED);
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

    record Notice(UUID id, String reference, int revision, long version, String currency,
                  SpendingPolicy.Mode mode, long previous, long proposed, java.time.Instant expires,
                  String status, int attempts, boolean received) {
        long excess() { return proposed - previous; }
    }

    List<Notice> notices(Actor actor, UUID meal) {
        return scoped(actor, () -> db.query("select * from buyer_notices(?)", (rs, i) ->
            new Notice(rs.getObject(1, UUID.class), rs.getString(2), rs.getInt(3), rs.getLong(4),
                rs.getString(5), SpendingPolicy.Mode.valueOf(rs.getString(6)), rs.getLong(7),
                rs.getLong(8), rs.getTimestamp(9).toInstant(), rs.getString(10),
                rs.getInt(11), rs.getBoolean(12)), meal));
    }

    String answer(Actor actor, UUID meal, Notice notice, boolean approve) {
        return scoped(actor, () -> db.queryForObject("select answer_notice(?,?,?,?,?)", String.class,
            meal, notice.id(), notice.revision(), notice.version(), approve));
    }

    boolean fulfill(Actor actor, UUID meal, String reference) {
        return scoped(actor, () -> db.queryForObject("select fulfill_approved(?,?)",
            Boolean.class, meal, reference));
    }

    SpendingPolicy.Statement balance(Actor actor, UUID meal) {
        return scoped(actor, () -> db.query("select * from service_balance(?)", (rs, i) ->
            new SpendingPolicy(rs.getLong(2), SpendingPolicy.Mode.valueOf(rs.getString(3)))
                .close(rs.getLong(1)), meal).stream().findFirst().orElseThrow(Denied::new));
    }

    enum Dispatch { SKIPPED, FAILED, DELIVERED }

    // Local test transport only. A real network sender must run outside this lock.
    Dispatch dispatch(Actor actor, UUID meal, UUID token, java.util.function.Predicate<UUID> transport) {
        return scoped(actor, () -> {
            int seq = db.queryForObject("select prepare_attempt(?,?)", Integer.class, meal, token);
            if (seq == 0) return Dispatch.SKIPPED;
            boolean delivered;
            try {
                delivered = transport.test(token);
            } catch (java.io.UncheckedIOException failure) {
                delivered = false;
            }
            db.queryForMap("select finish_attempt(?,?,?,?)", meal, token, seq, delivered);
            return delivered ? Dispatch.DELIVERED : Dispatch.FAILED;
        });
    }

    Receipt order(Actor actor, UUID session, Dinner.Item item, String category) {
        Objects.requireNonNull(session);
        Objects.requireNonNull(item);
        if (category == null || !category.matches("[A-Z][A-Z0-9_]{0,31}"))
            throw new IllegalArgumentException("Invalid category");
        return scoped(actor, () -> db.queryForObject("""
            select pinned_revision,line_minor,projected,on_hold,exceptional
            from record_order(?,?,?,?,?,?)
            """, (rs, index) -> new Receipt(rs.getInt(1), rs.getLong(2), rs.getLong(3),
                rs.getBoolean(4), rs.getBoolean(5)), session, item.reference(), item.quantity(),
                item.unitMinor(), category, item.alreadyServed()));
    }

    int submit(Actor actor, UUID deal, int expected, AgreementTerms terms) {
        if (expected < 0) throw new IllegalArgumentException("Invalid revision");
        return scoped(actor, () -> db.queryForObject("""
            select submit_terms(?,?,?,?,?,?,?,?,?,?,?,?::text[],?,?,?)
            """, Integer.class, deal, expected, Timestamp.from(terms.validFrom()),
            Timestamp.from(terms.validUntil()), Timestamp.from(terms.serviceStart()),
            Timestamp.from(terms.serviceEnd()), Timestamp.from(terms.paymentDue()),
            terms.plannedCount(), terms.currency(), terms.policy().limit(), terms.policy().mode().name(),
            terms.categories().stream().sorted().toArray(String[]::new), terms.verification().name(),
            terms.decisionContact(), terms.expiry().name()));
    }

    void sign(Actor actor, UUID deal, int revision) {
        if (revision < 1) throw new IllegalArgumentException("Invalid revision");
        scoped(actor, () -> db.queryForMap("select sign_terms(?,?)", deal, revision));
    }

    java.util.Optional<AgreementTerms> terms(Actor actor, UUID deal, int revision) {
        return scoped(actor, () -> db.query("""
            select valid_from,valid_until,service_start,service_end,payment_due,planned_count,
                   currency,ceiling_minor,mode,categories,verification,decision_contact,expiry_action
            from agreement_revision where agreement_id = ? and revision = ? and valid_from is not null
            """, (rs, index) -> new AgreementTerms(rs.getTimestamp(1).toInstant(),
                rs.getTimestamp(2).toInstant(), rs.getTimestamp(3).toInstant(),
                rs.getTimestamp(4).toInstant(), rs.getTimestamp(5).toInstant(), rs.getInt(6),
                rs.getString(7), new SpendingPolicy(rs.getLong(8), SpendingPolicy.Mode.valueOf(rs.getString(9))),
                java.util.Set.of((String[]) rs.getArray(10).getArray()),
                AgreementTerms.Verification.valueOf(rs.getString(11)), rs.getObject(12, UUID.class),
                AgreementTerms.Expiry.valueOf(rs.getString(13))), deal, revision).stream().findFirst());
    }

    List<UUID> agreements(Actor actor) {
        return scoped(actor, () -> db.queryForList("""
            select id from agreement where id in
                (select deal from actor_scope() where capability in ('owner','organizer','representative'))
            order by id
            """, UUID.class));
    }

    record StatementLine(String reference, long originalMinor, long billedMinor,
                         String correctionReason, boolean priorApprovalException) {}
    record Statement(Draft draft, String status, String reviewReason, List<StatementLine> lines) {
        Statement { lines = List.copyOf(lines); }
    }

    Draft submitStatement(Actor actor, UUID session, int expected, List<Dinner.Correction> changes) {
        var batch = List.copyOf(changes);
        if (expected < 0 || (expected == 0) != batch.isEmpty())
            throw new IllegalArgumentException("Only resubmissions require corrections");
        var keys = new java.util.HashSet<String>();
        for (var change : batch) {
            if (change.reference() == null || !keys.add(change.reference()) || change.replacement() < 0
                    || change.reason() == null || change.reason().isBlank())
                throw new IllegalArgumentException("Invalid statement correction");
        }
        int next = Math.incrementExact(expected);
        return scoped(actor, () -> {
            long total = db.queryForObject("""
                select submit_statement(?,?,?::text[],?::bigint[],?::text[])
                """, Long.class, session, expected,
                batch.stream().map(Dinner.Correction::reference).toArray(String[]::new),
                batch.stream().map(Dinner.Correction::replacement).toArray(Long[]::new),
                batch.stream().map(Dinner.Correction::reason).toArray(String[]::new));
            return new Draft(session,next,total);
        });
    }

    java.util.Optional<Statement> statement(Actor actor, UUID session, int version) {
        return scoped(actor, () -> db.query("select * from statement_details(?,?)", rs -> {
            if (!rs.next()) return java.util.Optional.<Statement>empty();
            var draft = new Draft(session,version,rs.getLong("total_minor"));
            String status = rs.getString("status");
            String reason = rs.getString("review_note");
            var lines = new java.util.ArrayList<StatementLine>();
            do {
                if (rs.getString("item_ref") != null)
                    lines.add(new StatementLine(rs.getString("item_ref"),rs.getLong("original_minor"),
                        rs.getLong("billed_minor"),rs.getString("correction_note"),rs.getBoolean("exceptional")));
            } while (rs.next());
            return java.util.Optional.of(new Statement(draft,status,reason,lines));
        }, session, version));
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
