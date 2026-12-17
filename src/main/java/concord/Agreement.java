package concord;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import concord.AgreementRevision.Side;

public record Agreement(String buyer, String supplier, List<AgreementRevision> history) {
    public Agreement {
        if (buyer == null || supplier == null || buyer.isBlank() || supplier.isBlank()
                || buyer.equals(supplier)) throw new IllegalArgumentException("Two parties required");
        history = List.copyOf(history);
        if (history.isEmpty()) throw new IllegalArgumentException("Missing proposal");
    }

    public static Agreement propose(String buyer, String supplier, SpendingPolicy policy) {
        return new Agreement(buyer, supplier, List.of(new AgreementRevision(1, Side.BUYER, policy, Set.of())));
    }

    public AgreementRevision current() {
        return history.getLast();
    }

    private void requireCurrent(int expected) {
        if (current().number() != expected) throw new IllegalStateException("Stale revision");
    }

    public Agreement counter(int expected, Side proposer, SpendingPolicy policy) {
        requireCurrent(expected);
        if (current().active()) throw new IllegalStateException("Agreement already activated");
        var next = new ArrayList<>(history);
        next.add(new AgreementRevision(Math.incrementExact(expected), proposer, policy, Set.of()));
        return new Agreement(buyer, supplier, next);
    }

    public Agreement accept(int expected, Side side) {
        requireCurrent(expected);
        if (current().accepted().contains(side)) return this;
        var next = new ArrayList<>(history);
        next.set(next.size() - 1, current().accept(side));
        return new Agreement(buyer, supplier, next);
    }
}
