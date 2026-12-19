package concord.web;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.HexFormat;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import jakarta.servlet.*;
import jakarta.servlet.http.*;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

/** Per-run synthetic identities, only for the loopback demo. */
@org.springframework.context.annotation.Profile("!durable")
@Component
class Access extends OncePerRequestFilter {
    private final String seed;

    Access(@Value("${CONCORD_SEED}") String seed) {
        if (seed.length() < 32) throw new IllegalArgumentException("Missing demo seed");
        this.seed = seed;
    }

    static String token(String seed, String actor) {
        try {
            var mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(seed.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            return actor + "." + HexFormat.of().formatHex(mac.doFinal(actor.getBytes(StandardCharsets.UTF_8)));
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    @Override protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
            FilterChain chain) throws ServletException, IOException {
        if (request.getRequestURI().startsWith("/agreements")) {
            var header = request.getHeader("Authorization");
            if (header == null || !header.matches("Bearer [a-z0-9]{1,32}\\.[0-9a-f]{64}")) {
                response.setStatus(401);
                return;
            }
            String actor = header.substring(7, header.indexOf('.'));
            if (!MessageDigest.isEqual(header.substring(7).getBytes(StandardCharsets.UTF_8),
                    token(seed, actor).getBytes(StandardCharsets.UTF_8))) {
                response.setStatus(401);
                return;
            }
            request.setAttribute("actor", actor);
            response.setHeader("Cache-Control", "no-store");
        }
        chain.doFilter(request,response);
    }
}
