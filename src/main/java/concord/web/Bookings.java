package concord.web;

import concord.*;
import com.fasterxml.jackson.annotation.*;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.persistence.*;
import java.util.*;
import java.util.function.Function;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import static concord.AgreementRevision.Side;

@org.springframework.context.annotation.Profile("!durable")
@Service
@Transactional
class Bookings {
    enum Role { BUYER, SUPPLIER, CASHIER }
    static class Denied extends RuntimeException {}
    static class Missing extends RuntimeException {}

    private final ObjectMapper codec = new ObjectMapper().findAndRegisterModules()
        .setVisibility(PropertyAccessor.FIELD, JsonAutoDetect.Visibility.ANY);
    private final JdbcTemplate db;
    private final EntityManager em;

    Bookings(JdbcTemplate db, EntityManager em) {
        this.db = db;
        this.em = em;
    }

    private Role identify(String actor) {
        db.queryForObject("select set_config('concord.actor', ?, true)", String.class, actor);
        var roles = db.queryForList("select capability from membership where actor=? and active",
                String.class, actor);
        if (roles.isEmpty()) throw new Denied();
        return Role.valueOf(roles.getFirst());
    }

    private String encode(Object value) {
        try { return codec.writeValueAsString(value); }
        catch (JsonProcessingException e) { throw new IllegalStateException("Cannot persist", e); }
    }

    private <T> T decode(String data, Class<T> type) {
        try { return codec.readValue(data, type); }
        catch (JsonProcessingException e) { throw new IllegalStateException("Cannot restore", e); }
    }

    Map<String,Object> propose(String actor, String supplier, SpendingPolicy policy) {
        if (identify(actor) != Role.BUYER) throw new Denied();
        var agreement = Agreement.propose(actor, supplier, policy);
        var assigned = db.queryForList("""
            select c.actor from membership s join membership c on s.org=c.org
            where s.actor=? and s.active and s.capability='SUPPLIER'
            and c.active and c.capability='CASHIER'
            """, String.class, supplier);
        if (assigned.size() != 1) throw new IllegalArgumentException("Unassigned supplier");
        var row = new Booking();
        row.id = UUID.randomUUID();
        row.buyer = actor;
        row.supplier = supplier;
        row.cashier = assigned.getFirst();
        row.terms = encode(agreement);
        em.persist(row);
        audit(actor,row.id,1,"PROPOSE");
        return new State(row, Role.BUYER, agreement, null).view();
    }

    private void audit(String actor, UUID id, int revision, String action) {
        db.update("insert into audit_event(actor,booking_id,revision,action) values(?,?,?,?)",
                actor,id,revision,action);
    }

    <T> T apply(String actor, UUID id, String action, Function<State,T> operation) {
        var role = identify(actor);
        var row = em.find(Booking.class, id, action == null ? LockModeType.NONE : LockModeType.PESSIMISTIC_WRITE);
        if (row == null) throw new Missing();
        var owner = switch (role) {
            case BUYER -> row.buyer;
            case SUPPLIER -> row.supplier;
            case CASHIER -> row.cashier;
        };
        if (!actor.equals(owner)) throw new Denied();
        var state = new State(row, role, decode(row.terms, Agreement.class),
                row.dinner == null ? null : decode(row.dinner, Dinner.class));
        T result = operation.apply(state);
        if (action != null) {
            row.terms = encode(state.agreement);
            if (state.dinner != null) row.dinner = encode(state.dinner);
            audit(actor,id,state.agreement.current().number(),action);
        }
        return result;
    }

    final class State {
        private final Booking row;
        private final Role role;
        private Agreement agreement;
        private Dinner dinner;

        State(Booking row, Role role, Agreement agreement, Dinner dinner) {
            this.row = row;
            this.role = role;
            this.agreement = agreement;
            this.dinner = dinner;
        }

        void require(Role expected) {
            if (role != expected) throw new Denied();
        }

        Side side() {
            if (role == Role.CASHIER) throw new Denied();
            return role == Role.BUYER ? Side.BUYER : Side.SUPPLIER;
        }

        Map<String,Object> accept(int revision) {
            agreement = agreement.accept(revision, side());
            return view();
        }

        Map<String,Object> counter(int expected, SpendingPolicy policy) {
            agreement = agreement.counter(expected, side(), policy);
            return view();
        }

        void confirm(int count) {
            require(Role.BUYER);
            if (!agreement.current().active() || dinner != null) throw new IllegalStateException();
            if (count <= 0) throw new IllegalArgumentException();
            row.attendance = count;
        }

        void open() {
            require(Role.CASHIER);
            if (row.attendance == null || dinner != null) throw new IllegalStateException();
            dinner = Dinner.open(agreement.current(), row.attendance);
        }

        Dinner session(Role expected) {
            require(expected);
            if (dinner == null) throw new IllegalStateException();
            return dinner;
        }

        Dinner.Line order(Dinner.Item item) {
            var line = session(Role.CASHIER).order(item, java.time.Instant.now());
            if (line.expires() != null)
                db.update("insert into notice(booking_id,reference) values(?,?) on conflict do nothing",
                        row.id, item.reference());
            return line;
        }

        Map<String,Object> view() {
            var data = new LinkedHashMap<String,Object>();
            data.put("id",row.id);
            data.put("currency","TRY");
            data.put("attendance",row.attendance);
            var current = agreement.current();
            data.put("active",current.active());
            if (role != Role.CASHIER) {
                data.put("revision",current.number());
                data.put("history",agreement.history());
                data.put("policy",current.policy());
                data.put("accepted",current.accepted());
                data.put("buyer",row.buyer);
                data.put("supplier",row.supplier);
            }
            if (dinner != null) {
                data.put("version",dinner.version());
                data.put("limit",dinner.limit());
                data.put("actual",dinner.total());
                data.put("lines",dinner.lines());
                data.put("fulfilled",dinner.fulfilled());
                data.put("decisions",dinner.decisions());
                data.put("corrections",dinner.corrections());
                data.put("drafts",dinner.drafts());
                data.put("reviews",dinner.reviews());
                data.put("notices",db.queryForList("select reference,attempts,delivered from notice where booking_id=?",row.id));
            }
            return data;
        }
    }
}
