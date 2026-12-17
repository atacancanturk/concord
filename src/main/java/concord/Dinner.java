package concord;

import java.time.Instant;
import java.util.*;
import static concord.SpendingPolicy.OrderAction.*;

/** One synthetic TRY session. Only commands can change its fulfillment ledger. */
public final class Dinner {
    public enum Verdict { ACCEPTED, DISPUTED, CORRECTION_REQUESTED }
    public record Item(String reference, int quantity, long unitMinor, boolean alreadyServed) {
        public Item {
            if (reference == null || !reference.matches("[A-Za-z0-9_-]{1,64}") || quantity <= 0 || unitMinor < 0)
                throw new IllegalArgumentException("Invalid order");
            Math.multiplyExact(unitMinor, quantity);
        }
        long amount() { return Math.multiplyExact(unitMinor, quantity); }
    }
    public record Line(Item item, int version, long projected, long limit, long excess, boolean held, Instant expires) {}
    public record Correction(String reference, long replacement, String reason) {}
    public record Review(Verdict verdict, String reason) {}
    public record Draft(int number, SpendingPolicy.Statement amounts, int corrections) {}

    private int revision;
    private int attendance;
    private int version;
    private SpendingPolicy policy;
    private Map<String, Line> lines = new LinkedHashMap<>();
    private Map<String, Boolean> decisions = new HashMap<>();
    private Set<String> fulfilled = new HashSet<>();
    private List<Correction> corrections = new ArrayList<>();
    private List<Draft> drafts = new ArrayList<>();
    private Map<Integer, Review> reviews = new HashMap<>();

    private Dinner() {}

    public static Dinner open(AgreementRevision terms, int attendance) {
        if (!terms.active()) throw new IllegalStateException("Both parties must accept");
        if (attendance < 1) throw new IllegalArgumentException("Invalid attendance");
        var dinner = new Dinner();
        dinner.attendance = attendance;
        dinner.revision = terms.number();
        dinner.policy = terms.policy();
        return dinner;
    }

    public List<Line> lines() { return List.copyOf(lines.values()); }
    public List<Draft> drafts() { return List.copyOf(drafts); }
    public Map<Integer, Review> reviews() { return Map.copyOf(reviews); }
    public List<Correction> corrections() { return List.copyOf(corrections); }
    public Set<String> fulfilled() { return Set.copyOf(fulfilled); }
    public Map<String, Boolean> decisions() { return Map.copyOf(decisions); }
    public int attendance() { return attendance; }
    public int version() { return version; }
    public long limit() { return policy.limit(); }

    private long amount(String reference) {
        for (var change : corrections.reversed())
            if (change.reference().equals(reference)) return change.replacement();
        return lines.get(reference).item().amount();
    }

    public long total() {
        long sum = 0;
        for (String reference : fulfilled) sum = Math.addExact(sum, amount(reference));
        return sum;
    }

    private void requireOpen() {
        if (!drafts.isEmpty()) throw new IllegalStateException("Service closed");
    }

    public Line order(Item item, Instant now) {
        var key = item.reference();
        var existing = lines.get(key);
        if (existing != null) {
            if (!existing.item().equals(item)) throw new IllegalStateException("Changed retry");
            return existing;
        }
        requireOpen();
        long actual = total();
        var action = policy.beforeOrder(actual, item.amount());
        boolean hold = action == HOLD_AND_REQUEST_APPROVAL && !item.alreadyServed();
        long projected = Math.addExact(actual, item.amount());
        var line = new Line(item, Math.incrementExact(version), projected,
                limit(), Math.max(0, projected - limit()), hold, action == ALLOW ? null : now.plusSeconds(900));
        lines.put(key, line);
        version = line.version();
        if (!hold) fulfilled.add(key);
        return line;
    }

    public boolean pending(String key) {
        var line = lines.get(key);
        return line != null && line.expires() != null && !decisions.containsKey(key);
    }

    public void decide(String key, int expectedRevision, int expectedVersion, boolean approve, Instant now) {
        requireOpen();
        var line = lines.get(key);
        if (!pending(key) || expectedRevision != revision || expectedVersion != version
                || version != line.version() || !now.isBefore(line.expires()))
            throw new IllegalStateException("Decision requires review");
        if (approve) policy = new SpendingPolicy(line.projected(), policy.mode());
        decisions.put(key, approve);
        version = Math.incrementExact(version);
    }

    public void fulfill(String key) {
        requireOpen();
        var line = lines.get(key);
        if (!Boolean.TRUE.equals(decisions.get(key)) || fulfilled.contains(key)
                || policy.beforeOrder(total(), line.item().amount()) != ALLOW)
            throw new IllegalStateException("Cannot fulfill");
        fulfilled.add(key);
        version = Math.incrementExact(version);
    }

    public Draft close() {
        if (!drafts.isEmpty() && drafts.getLast().corrections() == corrections.size())
            throw new IllegalStateException("No correction to submit");
        var draft = new Draft(Math.incrementExact(drafts.size()), policy.close(total()), corrections.size());
        drafts.add(draft);
        return draft;
    }

    public void review(int number, Verdict verdict, String reason) {
        if (drafts.isEmpty() || number != drafts.size() || reviews.containsKey(number))
            throw new IllegalStateException("Draft not open for review");
        if (verdict == null || (verdict != Verdict.ACCEPTED && (reason == null || reason.isBlank())))
            throw new IllegalArgumentException("Decision and reason required");
        reviews.put(number, new Review(verdict, reason));
    }

    public void correct(String key, long replacement, String reason) {
        var review = reviews.get(drafts.size());
        if (review == null || review.verdict() == Verdict.ACCEPTED)
            throw new IllegalStateException("Correction requires buyer review");
        if (!fulfilled.contains(key) || replacement < 0 || reason == null || reason.isBlank())
            throw new IllegalArgumentException("Invalid correction");
        Math.addExact(Math.subtractExact(total(), amount(key)), replacement);
        corrections.add(new Correction(key, replacement, reason));
        version = Math.incrementExact(version);
    }
}
