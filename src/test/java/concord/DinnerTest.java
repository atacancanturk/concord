package concord;

import java.time.Instant;
import static concord.SpendingPolicy.Mode.*;
import static concord.AgreementRevision.Side.*;
import static concord.Dinner.*;

public class DinnerTest {
    private static final Instant NOW = Instant.parse("2026-12-14T19:00:00Z");
    private static void check(boolean ok) {
        if (!ok) throw new AssertionError();
    }
    private static void conflict(Runnable action) {
        try {
            action.run();
            throw new AssertionError("Expected conflict");
        } catch (IllegalStateException expected) { }
    }

    public static void main(String[] args) {
        var offer = Agreement.propose("buyer", "venue", new SpendingPolicy(50_000_000, REQUIRE_PRIOR_APPROVAL));
        conflict(() -> open(offer.current(), 200));
        var terms = offer.accept(1, BUYER).accept(1, SUPPLIER).current();
        var dinner = open(terms, 200);
        var meals = new Item("meals", 200, 245_000, false);
        var extra = new Item("extra", 1, 5_300_000, false);
        dinner.order(meals, NOW);
        var line = dinner.order(extra, NOW);
        check(line.held() && dinner.total() == 49_000_000 && dinner.order(extra, NOW).equals(line));
        conflict(() -> dinner.order(new Item("extra", 2, 1, false), NOW));
        conflict(() -> dinner.decide("extra", 1, line.version(), true, NOW.plusSeconds(901)));
        conflict(() -> dinner.decide("extra", 2, line.version(), true, NOW));
        var draft = dinner.close();
        check(draft.amounts().actual() == 49_000_000 && dinner.pending("extra"));
        conflict(() -> dinner.decide("extra", 1, line.version(), true, NOW));
        dinner.review(1, Verdict.DISPUTED, "Check dessert");
        conflict(() -> dinner.review(1, Verdict.ACCEPTED, ""));
        dinner.correct("meals", 48_000_000, "One course removed");
        check(dinner.close().amounts().actual() == 48_000_000 && draft.amounts().actual() == 49_000_000);
        dinner.review(2, Verdict.ACCEPTED, "");
        conflict(() -> dinner.correct("meals", 1, "locked"));

        var approved = open(terms, 200);
        approved.order(meals, NOW);
        var request = approved.order(extra, NOW);
        approved.decide("extra", 1, request.version(), true, NOW);
        check(approved.total() == 49_000_000);
        approved.fulfill("extra");
        conflict(() -> approved.fulfill("extra"));
        check(approved.close().amounts().withinCommitment() == 54_300_000);

        var exception = open(terms, 200);
        exception.order(meals, NOW);
        var delivered = exception.order(new Item("late", 1, 5_300_000, true), NOW);
        exception.decide("late", 1, delivered.version(), false, NOW);
        check(exception.close().amounts().review() == SpendingPolicy.Review.PRIOR_APPROVAL_EXCEPTION);
        var stale = open(terms, 200);
        stale.order(meals, NOW);
        var waiting = stale.order(extra, NOW);
        stale.order(new Item("tea", 1, 100, false), NOW);
        conflict(() -> stale.decide("extra", 1, waiting.version(), true, NOW));
        var boundary = open(terms, 1);
        var exact = boundary.order(new Item("exact", 200, 250_000, false), NOW);
        check(!exact.held() && boundary.total() == 50_000_000);
        var over = boundary.order(new Item("one", 1, 1, false), NOW);
        check(over.held() && over.excess() == 1 && boundary.total() == 50_000_000);
        conflict(() -> boundary.order(new Item("one", 1, 1, true), NOW));
        try {
            new Item("overflow", 2, Long.MAX_VALUE, false);
            throw new AssertionError("Product overflow accepted");
        } catch (ArithmeticException expected) { }
        try {
            boundary.order(new Item("overflow", 1, Long.MAX_VALUE, false), NOW);
            throw new AssertionError("Sum overflow accepted");
        } catch (ArithmeticException expected) { }
        check(boundary.version() == 2 && boundary.lines().size() == 2);
        check(boundary.close().amounts().actual() == 50_000_000);
        check(boundary.order(over.item(), NOW).equals(over));
        var timeout = open(terms, 200);
        timeout.order(meals, NOW);
        var due = timeout.order(extra, NOW);
        conflict(() -> timeout.decide("extra", 1, due.version(), true, due.expires()));
        check(timeout.pending("extra") && timeout.total() == 49_000_000);
        for (var mode : new SpendingPolicy.Mode[] {REVIEW_EXCESS, REVIEW_TOTAL}) {
            var deal = Agreement.propose("buyer", "venue", new SpendingPolicy(50_000_000, mode))
                .accept(1, BUYER).accept(1, SUPPLIER);
            var served = open(deal.current(), 200);
            served.order(meals, NOW);
            var alert = served.order(extra, NOW);
            check(!alert.held() && served.pending("extra"));
            served.decide("extra",1,alert.version(),false,NOW);
            var bill = served.close().amounts();
            check(bill.actual() == 54_300_000);
            check(bill.pending() == (mode == REVIEW_EXCESS ? 4_300_000 : 54_300_000));
        }
        var revisions = open(terms, 200);
        revisions.order(meals, NOW);
        revisions.order(extra, NOW);
        var first = revisions.close();
        revisions.review(1, Verdict.DISPUTED, "Check menu price");
        try {
            revisions.correct("extra", 0, "Held line");
            throw new AssertionError("Held line corrected");
        } catch (IllegalArgumentException expected) { }
        revisions.correct("meals", 48_000_000, "Corrected menu price");
        var second = revisions.close();
        conflict(() -> revisions.review(1, Verdict.ACCEPTED, ""));
        revisions.review(2, Verdict.CORRECTION_REQUESTED, "Apply agreed price");
        revisions.correct("meals", 48_500_000, "Agreed menu total");
        var third = revisions.close();
        revisions.review(3, Verdict.ACCEPTED, "");
        check(first.amounts().actual() == 49_000_000 && second.amounts().actual() == 48_000_000
            && third.amounts().actual() == 48_500_000 && revisions.corrections().size() == 2);
        conflict(() -> revisions.correct("meals", 0, "Already accepted"));
        System.out.println("Passed statement version and dispute checks.");
        System.out.println("Passed service, decision and draft checks.");
    }
}
