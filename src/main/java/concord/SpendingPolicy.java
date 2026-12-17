package concord;

import java.util.Objects;

/**
 * Pure arithmetic for one synthetic TRY agreement. All amounts are in kurus.
 * An accepted revision supplies the limit and the policy. An authorized
 * increase is represented by a new effective limit outside this example.
 */
public record SpendingPolicy(long limit, Mode mode) {
    public enum Mode {
        REVIEW_EXCESS,
        REVIEW_TOTAL,
        REQUIRE_PRIOR_APPROVAL
    }

    public enum OrderAction {
        ALLOW, ALLOW_AND_REQUEST_REVIEW, HOLD_AND_REQUEST_APPROVAL
    }

    public enum Review {
        NORMAL, EXCESS_PENDING, TOTAL_PENDING, PRIOR_APPROVAL_EXCEPTION
    }

    public record Statement(long actual, long withinCommitment, long pending, Review review) {}

    public SpendingPolicy {
        requireNonNegative(limit);
        Objects.requireNonNull(mode, "An agreement must specify a policy");
    }

    // Check the next order before service. No persistence or delivery occurs here.
    public OrderAction beforeOrder(long actual, long nextOrder) {
        requireNonNegative(actual);
        requireNonNegative(nextOrder);
        long projected = Math.addExact(actual, nextOrder);
        if (projected <= limit) {
            return OrderAction.ALLOW;
        }
        return mode == Mode.REQUIRE_PRIOR_APPROVAL
            ? OrderAction.HOLD_AND_REQUEST_APPROVAL
            : OrderAction.ALLOW_AND_REQUEST_REVIEW;
    }

    // Include only fulfilled orders. Even an exceptional delivery must stay visible.
    public Statement close(long actual) {
        requireNonNegative(actual);
        if (actual <= limit) {
            return new Statement(actual, actual, 0, Review.NORMAL);
        }
        return switch (mode) {
            case REVIEW_EXCESS ->
                new Statement(actual, limit, actual - limit, Review.EXCESS_PENDING);
            case REVIEW_TOTAL ->
                new Statement(actual, 0, actual, Review.TOTAL_PENDING);
            case REQUIRE_PRIOR_APPROVAL ->
                new Statement(actual, limit, actual - limit, Review.PRIOR_APPROVAL_EXCEPTION);
        };
    }

    private static void requireNonNegative(long amount) {
        if (amount < 0) {
            throw new IllegalArgumentException("Amounts must be non-negative");
        }
    }
}
