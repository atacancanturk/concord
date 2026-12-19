package concord;

import java.time.Instant;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;

/** One complete durable revision. Planned attendance never determines cost. */
public record AgreementTerms(Instant validFrom, Instant validUntil, Instant serviceStart,
        Instant serviceEnd, Instant paymentDue, int plannedCount, String currency,
        SpendingPolicy policy, Set<String> categories, Verification verification,
        UUID decisionContact, Expiry expiry) {
    public enum Verification { REPRESENTATIVE, INVITATION }
    public enum Expiry { STOP_NEW_SERVICE }

    public AgreementTerms {
        Objects.requireNonNull(policy);
        Objects.requireNonNull(verification);
        Objects.requireNonNull(decisionContact);
        Objects.requireNonNull(expiry);
        for (var time : java.util.List.of(validFrom, validUntil, serviceStart, serviceEnd, paymentDue)) {
            if (time.getNano() % 1000 != 0) throw new IllegalArgumentException("Use microsecond precision");
        }
        if (validFrom.isAfter(serviceStart) || !serviceStart.isBefore(serviceEnd)
                || serviceEnd.isAfter(validUntil) || paymentDue.isBefore(serviceEnd))
            throw new IllegalArgumentException("Invalid service, validity or due time");
        if (plannedCount < 1 || !"TRY".equals(currency))
            throw new IllegalArgumentException("Positive headcount and TRY required");
        categories = Set.copyOf(categories);
        if (categories.isEmpty() || categories.stream().anyMatch(c -> !c.matches("[A-Z][A-Z0-9_]{0,31}")))
            throw new IllegalArgumentException("Invalid category codes");
    }

    public boolean canSignAt(Instant now) {
        return !now.isBefore(validFrom) && now.isBefore(serviceEnd);
    }

    public boolean permits(String category, Instant now) {
        return !now.isBefore(serviceStart) && now.isBefore(serviceEnd) && categories.contains(category);
    }
}
