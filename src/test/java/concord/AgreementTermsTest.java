package concord;

import java.time.Instant;
import java.util.HashSet;
import java.util.Set;
import java.util.UUID;

public class AgreementTermsTest {
    private static final Instant ZERO = Instant.parse("2026-12-20T00:00:00Z");

    private static AgreementTerms terms(int start, int end, int due, int count, String currency, Set<String> codes) {
        return new AgreementTerms(ZERO, ZERO.plusSeconds(100), ZERO.plusSeconds(start),
            ZERO.plusSeconds(end), ZERO.plusSeconds(due), count, currency,
            new SpendingPolicy(0, SpendingPolicy.Mode.REQUIRE_PRIOR_APPROVAL), codes,
            AgreementTerms.Verification.REPRESENTATIVE, UUID.randomUUID(), AgreementTerms.Expiry.STOP_NEW_SERVICE);
    }

    private static void rejects(Runnable action) {
        try {
            action.run();
            throw new AssertionError("Invalid terms accepted");
        } catch (IllegalArgumentException expected) { }
    }

    public static void main(String[] args) {
        var codes = new HashSet<>(Set.of("MEAL"));
        var offer = terms(10, 90, 110, 200, "TRY", codes);
        codes.add("EXTRA");
        if (offer.canSignAt(ZERO.minusNanos(1)) || !offer.canSignAt(ZERO)
                || offer.canSignAt(ZERO.plusSeconds(90)) || offer.canSignAt(ZERO.plusSeconds(100))
                || offer.permits("MEAL", ZERO) || !offer.permits("MEAL", ZERO.plusSeconds(10))
                || offer.permits("EXTRA", ZERO.plusSeconds(10))
                || offer.permits("MEAL", ZERO.plusSeconds(90)))
            throw new AssertionError("Window or category mismatch");
        rejects(() -> terms(-1, 90, 110, 1, "TRY", codes));
        rejects(() -> terms(10, 10, 110, 1, "TRY", codes));
        rejects(() -> terms(10, 101, 110, 1, "TRY", codes));
        rejects(() -> terms(10, 90, 89, 1, "TRY", codes));
        rejects(() -> terms(10, 90, 110, 0, "TRY", codes));
        rejects(() -> terms(10, 90, 110, 1, "USD", codes));
        rejects(() -> terms(10, 90, 110, 1, "TRY", Set.of()));
        rejects(() -> terms(10, 90, 110, 1, "TRY", Set.of(" ")));
        System.out.println("Passed agreement terms checks.");
    }
}
