package concord.web;

import com.fasterxml.jackson.databind.*;
import java.net.URI;
import java.net.http.*;
import java.util.*;
import java.util.concurrent.*;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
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

    private JsonNode call(String actor, String path, String body, int expected) throws Exception {
        var request = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + "/agreements" + path));
        if (actor != null) request.header("Authorization", "Bearer " + Access.token(System.getenv("CONCORD_SEED"), actor));
        if (body != null) request.header("Content-Type","application/json").POST(HttpRequest.BodyPublishers.ofString(body));
        var result = client.send(request.build(), HttpResponse.BodyHandlers.ofString());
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
