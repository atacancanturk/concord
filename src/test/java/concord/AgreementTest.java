package concord;

import static concord.SpendingPolicy.Mode.*;
import static concord.AgreementRevision.Side.*;

public class AgreementTest {
    private static void rejects(Class<? extends RuntimeException> type, Runnable action) {
        try {
            action.run();
            throw new AssertionError("Expected " + type);
        } catch (RuntimeException e) {
            if (!type.isInstance(e)) throw e;
        }
    }

    public static void main(String[] args) {
        var original = new SpendingPolicy(50_000_000, REVIEW_EXCESS);
        rejects(IllegalArgumentException.class, () -> Agreement.propose("a", "a", original));
        rejects(IllegalArgumentException.class, () -> Agreement.propose("", "b", original));
        requiresFreshConsent(original, new SpendingPolicy(55_000_000, REQUIRE_PRIOR_APPROVAL));
        requiresFreshConsent(original, new SpendingPolicy(original.limit(), REVIEW_TOTAL));
        System.out.println("Passed revision and consent checks.");
    }

    private static void requiresFreshConsent(SpendingPolicy original, SpendingPolicy revised) {
        var offer = Agreement.propose("buyer", "venue", original);
        var one = offer.accept(1, BUYER);
        if (one.current().active() || !one.accept(1, BUYER).equals(one))
            throw new AssertionError("Duplicate buyer consent");
        var counter = one.counter(1, SUPPLIER, revised);
        if (counter.current().active() || !counter.current().accepted().isEmpty()
            || !counter.history().getFirst().equals(one.current()))
            throw new AssertionError("Consent must stay on its original terms");
        rejects(IllegalStateException.class, () -> counter.accept(1, BUYER));
        rejects(IllegalStateException.class, () -> counter.counter(1, BUYER, original));
        var venue = counter.accept(2, SUPPLIER);
        if (venue.current().active()) throw new AssertionError("Stale approval carried over");
        var agreed = venue.accept(2, BUYER);
        if (!agreed.current().active() || !agreed.current().policy().equals(revised))
            throw new AssertionError("Wrong accepted policy");
        rejects(IllegalStateException.class, () -> agreed.counter(2, SUPPLIER, original));
        rejects(UnsupportedOperationException.class, () -> agreed.history().clear());
        rejects(UnsupportedOperationException.class, () -> one.current().accepted().clear());
    }
}
