package concord.web;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

@org.springframework.context.annotation.Profile("!durable")
@Component
@ConditionalOnProperty(name="concord.delivery.enabled", matchIfMissing=true)
class Delivery {
    private final JdbcTemplate db;

    Delivery(JdbcTemplate db) { this.db = db; }

    @Scheduled(fixedDelay=5000)
    void tick() {
        db.execute("select demo_delivery_tick()");
    }
}
