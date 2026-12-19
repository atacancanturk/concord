package concord.web;

import concord.Dinner.Item;
import concord.web.DurableAccess.Actor;
import concord.web.DurableAccess.Notice;
import java.util.UUID;
import java.util.Set;
import java.util.concurrent.Callable;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.dao.DataAccessException;
import org.springframework.test.context.ActiveProfiles;
import static concord.SpendingPolicy.Review.*;
import static concord.web.DurableAccess.Dispatch.*;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.NONE)
@ActiveProfiles("durable")
class DurableOverrunIT {
    @Autowired DurableAccess access;
    private static UUID id(int n) { return new UUID(0, Long.parseLong(Integer.toString(n),16)); }
    private static final Actor BUYER = new Actor(id(1),id(22));
    private static Actor staff(int site) { return new Actor(id(7000+site),id(8000+site)); }
    private static UUID session(int site) { return id(11100+site); }

    private Notice request(int site, long amount, boolean held) {
        var meal = session(site);
        var item = new Item("extra",1,amount,false);
        var receipt = access.order(staff(site),meal,item,"MEAL");
        assertEquals(held,receipt.held());
        assertEquals(receipt,access.order(staff(site),meal,item,"MEAL"));
        var notices = access.notices(BUYER,meal);
        assertEquals(1,notices.size());
        var n = notices.getFirst();
        assertEquals(amount,n.proposed());
        assertEquals("TRY",n.currency());
        assertEquals(1,n.revision());
        return n;
    }

    private void reject(String code, Runnable action) {
        var error = assertThrows(DataAccessException.class, action::run);
        assertEquals(code,assertInstanceOf(java.sql.SQLException.class,error.getMostSpecificCause()).getSQLState());
    }

    @Test void deliveryIsNotConsentAndConsentIsNotFulfillment() throws Exception {
        var meal = session(45);
        var n = request(45,1145,true);
        assertEquals(145,n.excess());
        var other = new Actor(id(1),id(21));
        assertTrue(access.notices(other,meal).isEmpty());
        reject("42501", () -> access.answer(other,meal,n,true));
        reject("42501", () -> access.answer(staff(45),meal,n,true));
        reject("42501", () -> access.dispatch(other,meal,n.id(),key -> fail()));
        var calls = new AtomicInteger();
        assertEquals(FAILED,access.dispatch(BUYER,meal,n.id(),key -> {
            assertEquals(n.id(),key);
            calls.incrementAndGet();
            throw new java.io.UncheckedIOException(new java.io.IOException("synthetic failure"));
        }));
        var start = new CyclicBarrier(2);
        Callable<DurableAccess.Dispatch> retry = () -> {
            start.await(5,TimeUnit.SECONDS);
            return access.dispatch(BUYER,meal,n.id(),key -> {
                assertEquals(n.id(),key);
                calls.incrementAndGet();
                return true;
            });
        };
        try (var pool = Executors.newFixedThreadPool(2)) {
            var first = pool.submit(retry);
            var second = pool.submit(retry);
            assertEquals(Set.of(DELIVERED,SKIPPED),
                Set.of(first.get(15,TimeUnit.SECONDS),second.get(15,TimeUnit.SECONDS)));
        }
        assertEquals(SKIPPED,access.dispatch(BUYER,meal,n.id(),key -> fail()));
        assertEquals(2,calls.get());
        var sent = access.notices(BUYER,meal).getFirst();
        assertTrue(sent.received());
        assertEquals("PENDING",sent.status());
        reject("23514", () -> access.fulfill(staff(45),meal,"extra"));
        var mismatch = new Notice(n.id(),n.reference(),2,n.version(),n.currency(),n.mode(),
            n.previous(),n.proposed(),n.expires(),n.status(),0,false);
        reject("23514", () -> access.answer(BUYER,meal,mismatch,true));
        assertEquals("APPROVED",access.answer(BUYER,meal,n,true));
        assertEquals("APPROVED",access.answer(BUYER,meal,n,true));
        reject("23505", () -> access.answer(BUYER,meal,n,false));
        assertEquals(0,access.balance(BUYER,meal).actual());
        assertTrue(access.fulfill(staff(45),meal,"extra"));
        assertFalse(access.fulfill(staff(45),meal,"extra"));
        assertEquals(1145,access.balance(BUYER,meal).withinCommitment());
    }

    @Test void deniedHoldNeverBilled() {
        var meal = session(46);
        var n = request(46,1300,true);
        assertEquals("DENIED",access.answer(BUYER,meal,n,false));
        reject("23514", () -> access.fulfill(staff(46),meal,"extra"));
        assertEquals(0,access.balance(BUYER,meal).actual());
        assertFalse(access.order(staff(46),meal,new Item("meal",1,1146,false),"MEAL").held());
    }

    @Test void expiredReviewExcessStaysUnresolvedUntilLateReply() {
        var meal = session(47);
        var n = request(47,1147,false);
        assertEquals("EXPIRED",n.status());
        assertEquals(SKIPPED,access.dispatch(BUYER,meal,n.id(),key -> fail()));
        assertEquals("LATE_REVIEW",access.answer(BUYER,meal,n,true));
        var bill = access.balance(BUYER,meal);
        assertEquals(EXCESS_PENDING,bill.review());
        assertEquals(147,bill.pending());
        assertEquals(1000,bill.withinCommitment());
    }

    @Test void exhaustedRetriesAndDenialKeepFullReview() {
        var meal = session(48);
        var n = request(48,1148,false);
        for (int i=0; i<3; i++) assertEquals(FAILED,access.dispatch(BUYER,meal,n.id(),key -> false));
        assertEquals(SKIPPED,access.dispatch(BUYER,meal,n.id(),key -> fail()));
        assertEquals("PENDING",access.notices(BUYER,meal).getFirst().status());
        assertEquals("DENIED",access.answer(BUYER,meal,n,false));
        var bill = access.balance(BUYER,meal);
        assertEquals(TOTAL_PENDING,bill.review());
        assertEquals(1148,bill.pending());
        assertEquals(1148,bill.actual());
    }

    @Test void laterOrderInvalidatesApproval() {
        var meal = session(49);
        var n = request(49,1300,true);
        access.order(staff(49),meal,new Item("meal",1,1149,false),"MEAL");
        assertEquals("STALE",access.notices(BUYER,meal).getFirst().status());
        assertEquals("LATE_REVIEW",access.answer(BUYER,meal,n,true));
        reject("23514", () -> access.fulfill(staff(49),meal,"extra"));
    }

    @Test void closedDinnerStaysClosed() {
        var meal = session(50);
        var notices = access.notices(BUYER,meal);
        assertEquals(2,notices.size());
        var n = notices.getLast();
        assertEquals("CLOSED_REVIEW",n.status());
        assertEquals("LATE_REVIEW",access.answer(BUYER,meal,n,true));
        assertEquals(PRIOR_APPROVAL_EXCEPTION,access.balance(BUYER,meal).review());
        reject("23514", () -> access.order(staff(50),meal,new Item("new",1,1,false),"MEAL"));
    }
}
