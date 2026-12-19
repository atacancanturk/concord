package concord.web;

import concord.Dinner.Correction;
import concord.Dinner.Item;
import concord.web.DurableAccess.Actor;
import concord.web.DurableAccess.Statement;
import java.sql.SQLException;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CyclicBarrier;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.dao.DataAccessException;
import org.springframework.test.context.ActiveProfiles;
import static concord.Dinner.Verdict.*;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.NONE)
@ActiveProfiles("durable")
class DurableStatementsIT {
    @Autowired DurableAccess access;
    private static UUID id(int n) { return new UUID(0, Long.parseLong(Integer.toString(n),16)); }
    private static final Actor BUYER = new Actor(id(1),id(22));
    private static Actor staff(int site) { return new Actor(id(7000+site),id(8000+site)); }
    private static Actor owner(int site) { return new Actor(id(2000+site),id(3000+site)); }
    private static UUID meal(int site) { return id(11100+site); }

    private Statement view(Actor actor, int site, int version) {
        return access.statement(actor,meal(site),version).orElseThrow();
    }

    private void reject(String state, Runnable work) {
        var error = assertThrows(DataAccessException.class,work::run);
        assertEquals(state,assertInstanceOf(SQLException.class,error.getMostSpecificCause()).getSQLState());
    }

    private void dinner(int site, boolean served) {
        var cashier = staff(site);
        var session = meal(site);
        assertFalse(access.order(cashier,session,new Item("meal",200,245000,false),"MEAL").held());
        var extra = access.order(cashier,session,new Item("extra",1,5300000,served),"DRINK");
        assertEquals(!served,extra.held());
        assertEquals(served,extra.priorApprovalException());
    }

    @Test void silentBuyerThenDisputeCorrectionAndAcceptance() {
        var cashier = staff(44);
        var venue = owner(44);
        var session = meal(44);
        dinner(44,false);
        assertEquals(49000000,access.submitStatement(cashier,session,0,List.of()).actualMinor());
        assertEquals("CLOSED_REVIEW",access.notices(BUYER,session).getFirst().status());
        for (var actor : List.of(cashier,venue,BUYER)) {
            var v1 = view(actor,44,1);
            assertEquals("SUBMITTED",v1.status());
            assertEquals(1,v1.lines().size());
            assertEquals("meal",v1.lines().getFirst().reference());
            assertEquals(49000000,v1.draft().actualMinor());
        }
        var change = new Correction("meal",48000000,"Corrected menu price");
        reject("23514", () -> access.submitStatement(cashier,session,1,List.of(change)));
        assertThrows(IllegalArgumentException.class, () -> access.review(BUYER,session,1,DISPUTED,"  "));
        access.review(BUYER,session,1,DISPUTED,"Check menu price");
        var disputed = view(BUYER,44,1);
        assertEquals("Check menu price",view(venue,44,1).reviewReason());
        assertEquals("DISPUTED",view(cashier,44,1).status());
        assertNull(view(cashier,44,1).reviewReason());
        reject("23514", () -> access.submitStatement(cashier,session,1,
            List.of(change,new Correction("extra",0,"Never served"))));
        assertTrue(access.statement(BUYER,session,2).isEmpty());
        reject("42501", () -> access.submitStatement(venue,session,1,List.of(change)));
        assertEquals(48000000,access.submitStatement(cashier,session,1,List.of(change)).actualMinor());
        reject("23514", () -> access.submitStatement(cashier,session,1,List.of(change)));
        reject("23514", () -> access.review(BUYER,session,1,ACCEPTED,null));
        var line = view(BUYER,44,2).lines().getFirst();
        assertEquals(49000000,line.originalMinor());
        assertEquals(48000000,line.billedMinor());
        assertEquals(change.reason(),line.correctionReason());
        access.review(BUYER,session,2,CORRECTION_REQUESTED,"Apply agreed price");
        var corrected = new Correction("meal",48500000,"Agreed menu total");
        access.submitStatement(cashier,session,2,List.of(corrected));
        access.review(BUYER,session,3,ACCEPTED,null);
        assertEquals(disputed,view(BUYER,44,1));
        assertEquals(line,view(BUYER,44,2).lines().getFirst());
        for (var actor : List.of(cashier,venue,BUYER)) {
            assertEquals("ACCEPTED",view(actor,44,3).status());
            assertEquals(48500000,view(actor,44,3).draft().actualMinor());
        }
        reject("23514", () -> access.submitStatement(cashier,session,3,List.of(change)));
        reject("23505", () -> access.review(BUYER,session,3,DISPUTED,"Too late"));
        reject("23514", () -> access.order(cashier,session,new Item("late",1,1,false),"MEAL"));
    }

    @Test void deliveredExceptionVisibleAcrossRoles() {
        dinner(43,true);
        var session = meal(43);
        access.submitStatement(staff(43),session,0,List.of());
        for (var actor : List.of(staff(43),owner(43),BUYER)) {
            var draft = view(actor,43,1);
            assertEquals(54300000,draft.draft().actualMinor());
            assertEquals(2,draft.lines().size());
            assertTrue(draft.lines().stream().anyMatch(l -> l.priorApprovalException()
                && l.reference().equals("extra") && l.billedMinor()==5300000));
        }
        assertEquals(4300000,access.balance(BUYER,session).pending());
        for (var outsider : List.of(staff(44),owner(44),new Actor(id(1),id(21)))) {
            assertTrue(access.statement(outsider,session,1).isEmpty());
            reject("42501", () -> access.submitStatement(outsider,session,0,List.of()));
        }
        for (var actor : List.of(staff(43),owner(43)))
            assertThrows(DurableAccess.Denied.class, () -> access.review(actor,session,1,ACCEPTED,null));
    }

    @Test void concurrentCloseCreatesOneVersion() throws Exception {
        var cashier = staff(42);
        var session = meal(42);
        access.order(cashier,session,new Item("meal",1,1142,false),"MEAL");
        reject("42501", () -> access.submitStatement(BUYER,session,0,List.of()));
        var barrier = new CyclicBarrier(2);
        Callable<String> close = () -> {
            barrier.await(5,TimeUnit.SECONDS);
            try {
                return "v"+access.submitStatement(cashier,session,0,List.of()).version();
            } catch (DataAccessException failure) {
                return assertInstanceOf(SQLException.class,failure.getMostSpecificCause()).getSQLState();
            }
        };
        try (var pool = Executors.newFixedThreadPool(2)) {
            var first = pool.submit(close);
            var second = pool.submit(close);
            assertEquals(Set.of("v1","23514"),Set.of(first.get(15,TimeUnit.SECONDS),second.get(15,TimeUnit.SECONDS)));
        }
        assertEquals(1,access.drafts(BUYER,session).size());
        assertEquals(1142,view(BUYER,42,1).draft().actualMinor());
    }
}
