package concord.web;

import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.context.annotation.Profile;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Component;

@Component
@Profile("durable")
class DurableStorage implements ApplicationRunner {
    private final JdbcTemplate db;

    DurableStorage(JdbcTemplate db) { this.db = db; }

    @Override
    public void run(ApplicationArguments args) {
        var ready = db.queryForObject("""
            select current_database() = 'concord_dev'
               and current_user = 'concord_runtime'
               and current_schema() = 'concord'
               and not has_schema_privilege(current_user, 'concord', 'CREATE')
               and not has_table_privilege(current_user, 'concord.schema_history', 'INSERT')
               and (select max(version) from concord.schema_history) >= 8
               and not (select rolsuper or rolbypassrls from pg_roles where rolname = current_user)
               and row_security_active('concord.agreement')
               and row_security_active('concord.draft_review')
               and row_security_active('concord.overrun_request')
               and row_security_active('concord.overrun_response')
               and row_security_active('concord.notice_attempt')
               and not has_table_privilege(current_user, 'concord.overrun_response', 'INSERT')
               and not exists (select id from concord.agreement)
               and to_regclass('concord.line_correction') is not null
               and not has_table_privilege(current_user, 'concord.revision_acceptance', 'UPDATE')
               and to_regclass('concord.cashier_shift') is not null
               and to_regclass('public.booking') is null
            """, Boolean.class);
        if (!Boolean.TRUE.equals(ready)) {
            throw new IllegalStateException("Unexpected durable schema or runtime permissions");
        }
        System.out.println("Concord durable storage verified.");
    }
}
