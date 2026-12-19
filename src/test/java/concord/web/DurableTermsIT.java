package concord.web;

import concord.AgreementTerms;
import concord.SpendingPolicy;
import concord.web.DurableAccess.Actor;
import java.sql.SQLException;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.dao.DataAccessException;
import org.springframework.test.context.ActiveProfiles;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.NONE)
@ActiveProfiles("durable")
class DurableTermsIT {
    @Autowired DurableAccess access;

    private static UUID id(int n) { return new UUID(0, Long.parseLong(Integer.toString(n), 16)); }

    private static void rejected(String state, Runnable action) {
        var error = assertThrows(DataAccessException.class, action::run);
        assertEquals(state, assertInstanceOf(SQLException.class, error.getMostSpecificCause()).getSQLState());
    }

    private AgreementTerms offer(Instant start, int count, UUID contact) {
        return new AgreementTerms(start, start.plusSeconds(7200), start, start.plusSeconds(7200),
            start.plusSeconds(86400), count, "TRY", new SpendingPolicy(1000, SpendingPolicy.Mode.REQUIRE_PRIOR_APPROVAL),
            Set.of("MEAL", "DRINK"), AgreementTerms.Verification.REPRESENTATIVE,
            contact, AgreementTerms.Expiry.STOP_NEW_SERVICE);
    }

    @Test void negotiateAsNamedParties() {
        var buyer = new Actor(id(1), id(22));
        var owner = new Actor(id(2050), id(3050));
        var other = new Actor(id(1), id(21));
        var deal = id(10150);
        var now = Instant.now().truncatedTo(ChronoUnit.SECONDS);
        var first = offer(now.plusSeconds(3600), 200, id(12150));
        var current = offer(now.minusSeconds(3600), 180, id(12150));
        rejected("42501", () -> access.submit(other, deal, 0, first));
        rejected("23514", () -> access.submit(buyer, deal, 0, offer(now, 200, id(12001))));
        rejected("23514", () -> access.submit(buyer, deal, 0, offer(now.minusSeconds(9000), 200, id(12150))));
        assertEquals(1, access.submit(buyer, deal, 0, first));
        rejected("23514", () -> access.sign(buyer, deal, 1));
        assertEquals(2, access.submit(owner, deal, 1, current));
        assertEquals(first, access.terms(owner, deal, 1).orElseThrow());
        assertEquals(current, access.terms(buyer, deal, 2).orElseThrow());
        assertTrue(access.terms(other, deal, 2).isEmpty());
        rejected("42501", () -> access.sign(other, deal, 2));
        rejected("23514", () -> access.sign(owner, deal, 1));
        access.sign(buyer, deal, 2);
        rejected("23505", () -> access.sign(buyer, deal, 2));
        access.sign(owner, deal, 2);
        rejected("23514", () -> access.submit(owner, deal, 2, first));
    }
}
