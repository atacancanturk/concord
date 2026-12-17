package concord.web;

import com.fasterxml.jackson.databind.*;
import java.net.URI;
import java.net.http.*;
import java.util.*;
import java.util.concurrent.*;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import static org.junit.jupiter.api.Assertions.*;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties="concord.delivery.enabled=false")
class FlowTest {
    @LocalServerPort int port;
    @org.springframework.beans.factory.annotation.Autowired org.springframework.jdbc.core.JdbcTemplate db;
    private final ObjectMapper json = new ObjectMapper();
    private final HttpClient client = HttpClient.newHttpClient();
    private static final String TERMS = """
        {"supplier":"venue1","currency":"TRY","limit":50000000,"mode":"REQUIRE_PRIOR_APPROVAL"}
        """;
    private static final String CHANGE = """
        {"expected":1,"currency":"TRY","limit":55000000,"mode":"REQUIRE_PRIOR_APPROVAL"}
        """;

    private HttpResponse<String> send(String actor, String path, String body) throws Exception {
        var request = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/agreements" + path));
        request.timeout(java.time.Duration.ofSeconds(15));
        if (actor != null) request.header("Authorization", "Bearer " + Access.token(System.getenv("CONCORD_SEED"), actor));
        if (body != null) request.header("Content-Type","application/json").POST(HttpRequest.BodyPublishers.ofString(body));
        return client.send(request.build(), HttpResponse.BodyHandlers.ofString());
    }

    private JsonNode call(String actor, String path, String body, int expected) throws Exception {
        var result = send(actor, path, body);
        assertEquals(expected, result.statusCode(), () -> actor + " " + path + " " + result.body());
        return json.readTree(result.body());
    }

    @Test void negotiation() throws Exception {
        call(null, "", TERMS, 401);
        call("cashier1", "", TERMS, 403);
        call("buyer1", "", TERMS.replace("TRY","EUR"), 400);
        call("buyer1", "", TERMS.replace("50000000","1.5"), 400);
        call("buyer1", "", TERMS.replace("\"REQUIRE_PRIOR_APPROVAL\"","null"), 400);
        var path = "/" + call("buyer1", "", TERMS, 201).get("id").asText();
        var accept = path + "/revisions/1/acceptances";
        call("buyer1", accept, "{}", 200);
        assertFalse(call("buyer1", accept, "{}", 200).get("active").asBoolean());
        call("buyer2", accept, "{}", 404);
        call("cashier1", accept, "{}", 403);
        call("venue1", path + "/revisions", CHANGE, 201);
        call("buyer1", accept, "{}", 409);
        var next = path + "/revisions/2/acceptances";
        assertFalse(call("venue1", next, "{}", 200).get("active").asBoolean());
        var active = call("buyer1", next, "{}", 200);
        assertTrue(active.get("active").asBoolean());
        assertEquals(55000000, active.at("/policy/limit").asLong());
        assertEquals("BUYER",active.at("/history/0/accepted/0").asText());
        assertFalse(call("cashier1",path,null,200).has("history"));
        call("venue1", path + "/revisions", CHANGE, 409);
        for (int i=2; i<=100; i++) call("venue"+i, path, null, 404);
        call("cashier2", path, null, 404);
        String second = "/" + call("buyer1", "", TERMS.replace("venue1","venue2"), 201).get("id").asText();
        call("venue1", second, null, 404);
        String third = "/" + call("buyer2", "", TERMS, 201).get("id").asText();
        call("buyer1", third, null, 404);
    }

    @Test void cashierCannotBypassOverrunByEditingAnOpenLine() throws Exception {
        var path = open();
        call("cashier1",path+"/corrections","{\"reference\":\"meals\",\"replacement\":56000000,\"reason\":\"Fix\"}",409);
        call("cashier1",path+"/orders",item("extra",5300000),200);
        var view = call("buyer1",path,null,200);
        assertEquals(49000000,view.get("actual").asLong());
        assertEquals(4300000,view.at("/lines/1/excess").asLong());
        assertEquals(2,view.get("version").asInt());
        call("buyer1",path+"/decisions","{\"reference\":\"extra\",\"revision\":1,\"version\":2}",400);
        call("cashier1",path+"/drafts","{}",201);
        call("buyer1",path+"/decisions","{\"reference\":\"extra\",\"revision\":1,\"version\":2,\"approve\":true}",409);
        assertTrue(call("buyer1",path,null,200).get("decisions").isEmpty());
    }

    @Test
    @org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable(named="CONCORD_BROWSER",matches="1")
    void browser() throws Exception {
        var process = new ProcessBuilder("node","evaluation/browser.cjs",Integer.toString(port))
                .redirectErrorStream(true).start();
        var output = new String(process.getInputStream().readAllBytes());
        assertEquals(0,process.waitFor(),output);
        System.out.println(output);
    }

    private String open() throws Exception {
        var path = "/" + call("buyer1", "", TERMS, 201).get("id").asText();
        call("cashier1", path + "/session", "{}", 409);
        for (var actor : List.of("buyer1","venue1")) call(actor,path+"/revisions/1/acceptances","{}",200);
        call("buyer1", path + "/attendance", "{\"count\":200}", 200);
        call("cashier1", path + "/session", "{}", 201);
        call("cashier1", path + "/orders", item("meals", 49000000), 200);
        return path;
    }

    private static String item(String key, long amount) {
        return "{\"reference\":\"" + key + "\",\"quantity\":1,\"unitMinor\":" + amount + ",\"alreadyServed\":false}";
    }

    @Test void notificationFailureIsNotApproval() throws Exception {
        var path = open();
        var line = call("cashier1",path+"/orders",item("extra",5300000),200);
        assertTrue(line.get("held").asBoolean());
        var worker = new Delivery(db);
        worker.tick();
        var failed = call("buyer1",path,null,200);
        assertEquals(1,failed.at("/notices/0/attempts").asInt());
        assertFalse(failed.at("/notices/0/delivered").asBoolean());
        worker.tick();
        worker.tick();
        var delivered = call("buyer1",path,null,200);
        assertEquals(2,delivered.at("/notices/0/attempts").asInt());
        assertTrue(delivered.at("/notices/0/delivered").asBoolean());
        assertTrue(delivered.get("decisions").isEmpty());
        var decision = """
            {"reference":"extra","revision":1,"version":2,"approve":true}
            """;
        call("venue1",path+"/decisions",decision,403);
        call("buyer1",path+"/decisions",decision,200);
        assertEquals(49000000,call("buyer1",path,null,200).get("actual").asLong());
        call("cashier1",path+"/orders/extra/fulfillment","{}",200);
        assertEquals(54300000,call("cashier1",path+"/drafts","{}",201).at("/amounts/actual").asLong());
        call("buyer1",path+"/decisions",decision,409);
        assertEquals(0,db.queryForObject("select count(*) from booking",Integer.class));
        assertThrows(org.springframework.dao.DataAccessException.class,() -> db.queryForList("select * from audit_event"));
    }

    @Test void reassignmentRemovesOnlyTheOldBookingLink() throws Exception {
        var terms = TERMS.replace("venue1","venue98");
        var old = "/" + call("buyer1","",terms,201).get("id").asText();
        var retained = "/" + call("buyer1","",terms,201).get("id").asText();
        call("cashier98",old,null,200);
        db.queryForObject("select reassign_test_booking(?)",Object.class,UUID.fromString(old.substring(1)));
        for (var link : List.of(old, "/" + UUID.randomUUID())) {
            var denied = send("cashier98",link,null);
            assertEquals(404,denied.statusCode());
            assertTrue(denied.body().isEmpty());
            call("cashier98",link+"/session","{}",404);
        }
        call("cashier98",retained,null,200);
        call("backup98",old,null,200);
        call("backup98",retained,null,404);
    }

    @Test void revokedCashierCannotReadOrPlaceAnOrder() throws Exception {
        var path = "/" + call("buyer1", "", TERMS.replace("venue1","venue99"), 201).get("id").asText();
        for (var actor : List.of("buyer1","venue99")) call(actor,path+"/revisions/1/acceptances","{}",200);
        call("buyer1",path+"/attendance","{\"count\":200}",200);
        call("cashier99",path+"/session","{}",201);
        call("cashier99",path,null,200);
        var before = call("buyer1",path,null,200);
        db.execute("select revoke_test_cashier()");
        for (var link : List.of(path, "/" + UUID.randomUUID())) {
            for (var response : List.of(send("cashier99",link,null),
                    send("cashier99",link+"/orders",item("extra",54000000)))) {
                assertEquals(403,response.statusCode());
                assertTrue(response.body().isEmpty());
                assertEquals("no-store",response.headers().firstValue("Cache-Control").orElseThrow());
            }
        }
        assertEquals(before,call("buyer1",path,null,200));
    }

    @Test void reusedConnectionForgetsActorAfterCommitAndRollback(
            @org.springframework.beans.factory.annotation.Autowired PlatformTransactionManager manager,
            @org.springframework.beans.factory.annotation.Autowired Bookings bookings) throws Exception {
        var path = open();
        call("cashier1",path+"/orders",item("extra",5300000),200);
        var id = UUID.fromString(path.substring(1));
        var tx = new TransactionTemplate(manager);
        for (boolean rollback : List.of(false,true)) {
            var pid = tx.execute(status -> {
                bookings.apply("buyer1",id,null,s -> s.view());
                assertEquals(1,db.queryForObject("select count(*) from notice where booking_id=?",Integer.class,id));
                if (rollback) status.setRollbackOnly();
                return db.queryForObject("select pg_backend_pid()",Integer.class);
            });
            tx.executeWithoutResult(status -> {
                assertEquals(pid,db.queryForObject("select pg_backend_pid()",Integer.class));
                assertTrue(db.queryForObject("select nullif(current_setting('concord.actor',true),'') is null",Boolean.class));
                assertEquals(0,db.queryForObject("select count(*) from booking",Integer.class));
                assertEquals(0,db.queryForObject("select count(*) from notice",Integer.class));
                assertThrows(Bookings.Missing.class, () -> bookings.apply("buyer2",id,null,s -> s.view()));
                assertEquals(0,db.queryForObject("select count(*) from notice where booking_id=?",Integer.class,id));
                status.setRollbackOnly();
            });
        }
    }

    @Test void finalAcceptanceRacesModeChange() throws Exception {
        var path = "/" + call("buyer1","",TERMS,201).get("id").asText();
        var accept = path + "/revisions/1/acceptances";
        call("buyer1",accept,"{}",200);
        var change = CHANGE.replace("55000000","50000000").replace("REQUIRE_PRIOR_APPROVAL","REVIEW_TOTAL");
        var start = new CyclicBarrier(2);
        try (var pool = Executors.newFixedThreadPool(2)) {
            var approval = pool.submit(() -> {
                start.await(5,TimeUnit.SECONDS);
                return send("venue1",accept,"{}").statusCode();
            });
            var counter = pool.submit(() -> {
                start.await(5,TimeUnit.SECONDS);
                return send("buyer1",path+"/revisions",change).statusCode();
            });
            int approved = approval.get();
            int changed = counter.get();
            var state = call("buyer1",path,null,200);
            assertEquals(50000000,state.at("/policy/limit").asLong());
            if (approved == 200) {
                assertEquals(409,changed);
                assertEquals(1,state.get("revision").asInt());
                assertTrue(state.get("active").asBoolean());
                assertEquals("REQUIRE_PRIOR_APPROVAL",state.at("/policy/mode").asText());
            } else {
                assertEquals(409,approved);
                assertEquals(201,changed);
                assertEquals(2,state.get("revision").asInt());
                assertEquals("REVIEW_TOTAL",state.at("/policy/mode").asText());
                assertFalse(state.get("active").asBoolean());
                assertTrue(state.get("accepted").isEmpty());
                assertEquals("BUYER",state.at("/history/0/accepted/0").asText());
                call("venue1",accept,"{}",409);
            }
        }
    }

    @Test void raceAndClose() throws Exception {
        var path = open();
        var orders = path + "/orders";
        try (var pool = Executors.newFixedThreadPool(2)) {
            var start = new CyclicBarrier(2);
            var results = new ArrayList<Future<JsonNode>>();
            for (var ref : List.of("a","b")) results.add(pool.submit(() -> {
                start.await();
                return call("cashier1",orders,item(ref,800000),200);
            }));
            var a = results.get(0).get();
            var b = results.get(1).get();
            assertNotEquals(a.get("held"), b.get("held"));
            assertEquals(a,call("cashier1",orders,item("a",800000),200));
            call("cashier1",orders,item("a",800001),409);
        }
        var cashier = call("cashier1", path, null, 200);
        assertFalse(cashier.has("accepted"));
        assertEquals(2, cashier.get("fulfilled").size());
        call("buyer1", orders, item("c",1),403);
        var closed = call("cashier1",path+"/drafts","{}",201);
        assertEquals(49800000,closed.at("/amounts/actual").asLong());
        call("buyer1",path+"/reviews","{\"number\":1,\"verdict\":\"DISPUTED\",\"reason\":\"Price\"}",200);
        call("cashier1",path+"/corrections","{\"reference\":\"meals\",\"replacement\":48000000,\"reason\":\"Price\"}",200);
        var next = call("cashier1",path+"/drafts","{}",201);
        assertEquals(48800000,next.at("/amounts/actual").asLong());
        assertEquals(2, call("buyer1",path,null,200).get("drafts").size());
    }
}
