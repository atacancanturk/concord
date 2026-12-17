package concord;

import static concord.SpendingPolicy.Mode.*;
import static concord.SpendingPolicy.Review.*;
import static concord.SpendingPolicy.OrderAction.*;
import concord.SpendingPolicy.Statement;
import java.util.Objects;

public final class SpendingPolicyTest {
    private static int checks;

    private static void expect(Object expected, Object actual) {
        if (!Objects.equals(expected, actual)) {
            throw new AssertionError("Expected " + expected + ", got " + actual);
        }
        checks++;
    }

    private static void expectError(Class<? extends RuntimeException> type, Runnable work) {
        try {
            work.run();
        } catch (RuntimeException ex) {
            if (!type.isInstance(ex)) throw ex;
            checks++;
            return;
        }
        throw new AssertionError("Expected " + type.getName());
    }

    public static void main(String[] args) {
        var excess = new SpendingPolicy(50_000_000, REVIEW_EXCESS);
        var total = new SpendingPolicy(50_000_000, REVIEW_TOTAL);
        var prior = new SpendingPolicy(50_000_000, REQUIRE_PRIOR_APPROVAL);
        for (var policy : new SpendingPolicy[]{excess, total, prior}) {
            expect(ALLOW, policy.beforeOrder(49_000_000, 1_000_000));
            expect(new Statement(0, 0, 0, NORMAL), policy.close(0));
            expect(new Statement(50_000_000, 50_000_000, 0, NORMAL), policy.close(50_000_000));
            expect(new Statement(49_000_000, 49_000_000, 0, NORMAL), policy.close(49_000_000));
            for (long amount : new long[]{0, 1, 49_999_999, 50_000_000, 50_000_001, 54_300_000, Long.MAX_VALUE}) {
                var result = policy.close(amount);
                expect(amount, Math.addExact(result.withinCommitment(), result.pending()));
                expect(amount, result.actual());
            }
        }
        expect(ALLOW_AND_REQUEST_REVIEW, excess.beforeOrder(49_000_000, 5_300_000));
        expect(ALLOW_AND_REQUEST_REVIEW, total.beforeOrder(49_000_000, 5_300_000));
        expect(HOLD_AND_REQUEST_APPROVAL, prior.beforeOrder(49_000_000, 5_300_000));
        expect(new Statement(54_300_000, 50_000_000, 4_300_000, EXCESS_PENDING), excess.close(54_300_000));
        expect(new Statement(54_300_000, 0, 54_300_000, TOTAL_PENDING), total.close(54_300_000));
        expect(new Statement(54_300_000, 50_000_000, 4_300_000, PRIOR_APPROVAL_EXCEPTION), prior.close(54_300_000));
        expect(1L, excess.close(50_000_001).pending());
        expectError(IllegalArgumentException.class, () -> new SpendingPolicy(-1, REVIEW_TOTAL));
        expectError(NullPointerException.class, () -> new SpendingPolicy(123, null));
        expectError(IllegalArgumentException.class, () -> excess.close(-1));
        expectError(IllegalArgumentException.class, () -> prior.beforeOrder(-1, 1));
        expectError(IllegalArgumentException.class, () -> prior.beforeOrder(1, -1));
        expectError(ArithmeticException.class, () -> total.beforeOrder(Long.MAX_VALUE, 1));
        System.out.println("Passed " + checks + " checks.");
    }
}
