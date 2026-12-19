package concord.web;

import concord.*;
import java.time.Instant;
import java.util.*;
import org.springframework.web.bind.annotation.*;
import static org.springframework.http.HttpStatus.*;
import static concord.web.Bookings.Role.*;

@org.springframework.context.annotation.Profile("!durable")
@RestController
@RequestMapping("/agreements")
class AgreementController {
    private final Bookings bookings;
    AgreementController(Bookings bookings) { this.bookings = bookings; }

    record Proposal(String supplier, String currency, Long limit, SpendingPolicy.Mode mode) {}
    record Counter(Integer expected, String currency, Long limit, SpendingPolicy.Mode mode) {}
    record Count(Integer count) {}
    record Order(String reference, Integer quantity, Long unitMinor, Boolean alreadyServed) {}
    record Decision(String reference, Integer revision, Integer version, Boolean approve) {}
    record Review(Integer number, Dinner.Verdict verdict, String reason) {}
    record Correction(String reference, Long replacement, String reason) {}

    private static <T> T required(T value) {
        if (value == null) throw new IllegalArgumentException();
        return value;
    }

    private static SpendingPolicy terms(String currency, Long amount, SpendingPolicy.Mode mode) {
        if (!"TRY".equals(currency)) throw new IllegalArgumentException();
        return new SpendingPolicy(required(amount), required(mode));
    }

    @PostMapping @ResponseStatus(CREATED)
    Map<String,Object> propose(@RequestAttribute String actor, @RequestBody Proposal body) {
        return bookings.propose(actor,body.supplier(),terms(body.currency(),body.limit(),body.mode()));
    }

    @GetMapping("/{id}")
    Map<String,Object> read(@RequestAttribute String actor, @PathVariable UUID id) {
        return bookings.apply(actor,id,null,Bookings.State::view);
    }

    @PostMapping("/{id}/revisions") @ResponseStatus(CREATED)
    Map<String,Object> counter(@RequestAttribute String actor, @PathVariable UUID id, @RequestBody Counter body) {
        return bookings.apply(actor,id,"COUNTER",s ->
                s.counter(required(body.expected()),terms(body.currency(),body.limit(),body.mode())));
    }

    @PostMapping("/{id}/revisions/{revision}/acceptances")
    Map<String,Object> accept(@RequestAttribute String actor, @PathVariable UUID id, @PathVariable int revision) {
        return bookings.apply(actor,id,"ACCEPT",s -> s.accept(revision));
    }

    @PostMapping("/{id}/attendance")
    void attendance(@RequestAttribute String actor, @PathVariable UUID id, @RequestBody Count body) {
        bookings.apply(actor,id,"ATTENDANCE",s -> { s.confirm(required(body.count())); return null; });
    }

    @PostMapping("/{id}/session") @ResponseStatus(CREATED)
    void open(@RequestAttribute String actor, @PathVariable UUID id) {
        bookings.apply(actor,id,"OPEN",s -> { s.open(); return null; });
    }

    @PostMapping("/{id}/orders")
    Dinner.Line order(@RequestAttribute String actor, @PathVariable UUID id, @RequestBody Order body) {
        return bookings.apply(actor,id,"ORDER",s -> s.order(new Dinner.Item(body.reference(),
                required(body.quantity()),required(body.unitMinor()),required(body.alreadyServed()))));
    }

    @PostMapping("/{id}/decisions")
    void decide(@RequestAttribute String actor, @PathVariable UUID id, @RequestBody Decision body) {
        bookings.apply(actor,id,"DECIDE",s -> {
            s.session(BUYER).decide(required(body.reference()),required(body.revision()),
                    required(body.version()),required(body.approve()),Instant.now());
            return null;
        });
    }

    @PostMapping("/{id}/orders/{reference}/fulfillment")
    void fulfill(@RequestAttribute String actor, @PathVariable UUID id, @PathVariable String reference) {
        bookings.apply(actor,id,"FULFILL",s -> { s.session(CASHIER).fulfill(reference); return null; });
    }

    @PostMapping("/{id}/drafts") @ResponseStatus(CREATED)
    Dinner.Draft close(@RequestAttribute String actor, @PathVariable UUID id) {
        return bookings.apply(actor,id,"SUBMIT",s -> s.session(CASHIER).close());
    }

    @PostMapping("/{id}/reviews")
    void review(@RequestAttribute String actor, @PathVariable UUID id, @RequestBody Review body) {
        bookings.apply(actor,id,"REVIEW",s -> {
            s.session(BUYER).review(required(body.number()),body.verdict(),body.reason());
            return null;
        });
    }

    @PostMapping("/{id}/corrections")
    void correct(@RequestAttribute String actor, @PathVariable UUID id, @RequestBody Correction body) {
        bookings.apply(actor,id,"CORRECT",s -> {
            s.session(CASHIER).correct(body.reference(),required(body.replacement()),body.reason());
            return null;
        });
    }

    @ExceptionHandler({IllegalArgumentException.class, ArithmeticException.class}) @ResponseStatus(BAD_REQUEST)
    void invalid() {}
    @ExceptionHandler(IllegalStateException.class) @ResponseStatus(CONFLICT)
    void conflict() {}
    @ExceptionHandler(Bookings.Missing.class) @ResponseStatus(NOT_FOUND)
    void absent() {}
    @ExceptionHandler(Bookings.Denied.class) @ResponseStatus(FORBIDDEN)
    void denied() {}
}
