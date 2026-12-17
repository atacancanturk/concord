package concord;

import java.math.BigDecimal;

public final class Demo {
    private static String tryAmount(long kurus) {
        return BigDecimal.valueOf(kurus, 2).toPlainString();
    }

    public static void main(String[] args) {
        long limit = 50_000_000L;
        long served = 49_000_000L;
        long order = 5_300_000L;
        var first = Agreement.propose("company", "venue", new SpendingPolicy(limit, SpendingPolicy.Mode.REVIEW_EXCESS))
            .accept(1, AgreementRevision.Side.BUYER);
        var counter = first.counter(1, AgreementRevision.Side.SUPPLIER,
            new SpendingPolicy(55_000_000L, SpendingPolicy.Mode.REVIEW_EXCESS));
        System.out.println("TRY 500000 -> TRY 550000, fresh acceptance required: " + counter.current());
        var active = counter.accept(2, AgreementRevision.Side.SUPPLIER).accept(2, AgreementRevision.Side.BUYER);
        System.out.println("Both accepted revision 2: " + active.current().active());
        System.out.println("Synthetic TRY | agreed limit 500000 | served 490000 | next order 53000");
        for (var mode : SpendingPolicy.Mode.values()) {
            var policy = new SpendingPolicy(limit, mode);
            var action = policy.beforeOrder(served, order);
            long actual = action == SpendingPolicy.OrderAction.HOLD_AND_REQUEST_APPROVAL
                ? served : Math.addExact(served, order);
            var result = policy.close(actual);
            System.out.printf("%s -> %s%n  actual %s | within commitment %s | pending %s | %s%n",
                mode, action, tryAmount(result.actual()), tryAmount(result.withinCommitment()),
                tryAmount(result.pending()), result.review());
        }
    }
}
