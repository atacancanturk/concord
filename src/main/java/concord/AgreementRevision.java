package concord;

import java.util.HashSet;
import java.util.Objects;
import java.util.Set;

public record AgreementRevision(int number, Side proposer, SpendingPolicy policy, Set<Side> accepted) {
    public enum Side { BUYER, SUPPLIER }

    public AgreementRevision {
        if (number < 1) throw new IllegalArgumentException("Invalid revision");
        Objects.requireNonNull(proposer);
        Objects.requireNonNull(policy);
        accepted = Set.copyOf(accepted);
    }

    public boolean active() {
        return accepted.contains(Side.BUYER) && accepted.contains(Side.SUPPLIER);
    }

    AgreementRevision accept(Side side) {
        var updated = new HashSet<>(accepted);
        updated.add(side);
        return new AgreementRevision(number, proposer, policy, updated);
    }
}
