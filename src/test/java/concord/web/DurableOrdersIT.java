package concord.web;

import concord.Dinner.Item;
import concord.web.DurableAccess.Actor;
import concord.web.DurableAccess.Receipt;
import java.sql.SQLException;
import java.util.List;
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
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.NONE)
@ActiveProfiles("durable")
class DurableOrdersIT {
    @Autowired DurableAccess access;
    private static UUID id(int n) { return new UUID(0, Long.parseLong(Integer.toString(n), 16)); }
    private static final UUID SESSION = id(11150);
    private static final Actor CASHIER = new Actor(id(7050), id(8050));

    private Receipt place(Item item) {
        return access.order(CASHIER, SESSION, item, "MEAL");
    }

    private List<Receipt> race(Item first, Item second) throws Exception {
        var start = new CyclicBarrier(2);
        try (var pool = Executors.newFixedThreadPool(2)) {
            var results = pool.invokeAll(List.<Callable<Receipt>>of(
                () -> { start.await(5, TimeUnit.SECONDS); return place(first); },
                () -> { start.await(5, TimeUnit.SECONDS); return place(second); }
            ), 20, TimeUnit.SECONDS);
            return List.of(results.getFirst().get(), results.getLast().get());
        }
    }

    private static void rejected(String state, Runnable action) {
        var error = assertThrows(DataAccessException.class, action::run);
        assertEquals(state, assertInstanceOf(SQLException.class, error.getMostSpecificCause()).getSQLState());
    }

    @Test void serializeOrdersAndReplayOriginalReceipts() throws Exception {
        var a = new Item("a", 4, 250, false);
        var b = new Item("b", 2, 500, false);
        for (var outsider : List.of(new Actor(id(1), id(22)), new Actor(id(2050), id(3050)),
                new Actor(id(7051), id(8051)), new Actor(id(7050), id(8051)))) {
            rejected("42501", () -> access.order(outsider, SESSION, a, "MEAL"));
        }
        rejected("23514", () -> access.order(CASHIER, SESSION, a, "OTHER"));
        var results = race(a, b);
        assertTrue(results.contains(new Receipt(2, 1000, 1000, false, false)));
        assertTrue(results.contains(new Receipt(2, 1000, 2000, true, false)));
        rejected("22003", () -> place(new Item("overflow", 1, Long.MAX_VALUE, false)));
        rejected("23505", () -> place(new Item("a", 2, 500, false)));
        rejected("23505", () -> place(new Item("a", 4, 250, true)));
        rejected("23505", () -> access.order(CASHIER, SESSION, a, "DRINK"));

        var served = new Item("served", 3, 50, true);
        var exception = new Receipt(2, 150, 1150, false, true);
        assertEquals(List.of(exception, exception), race(served, served));
        assertEquals(results.getFirst(), place(a));
        assertEquals(results.getLast(), place(b));
        rejected("23514", () -> access.order(CASHIER, id(11050), a, "MEAL"));
    }
}
