"""Phase 2.1 design examples only. No application or database dependencies."""
import unittest
from dataclasses import dataclass, replace


@dataclass(frozen=True)
class Membership:
    user: str
    org: str


@dataclass(frozen=True)
class Agreement:
    buyer: str
    provider: str
    venue: str
    session: str


A = Agreement("acme", "host", "north", "A")
B = Agreement("acme", "host", "north", "B")
C = Agreement("acme", "host", "south", "C")
D = Agreement("other", "host", "north", "D")
MEMBERS = {
    "buyer": Membership("lee", "acme"),
    "organizer": Membership("jo", "acme"),
    "owner": Membership("pat", "host"),
    "cashier": Membership("lee", "host"),
    "other": Membership("sam", "other"),
}
GRANTS = {
    "g1": ("buyer", "representative"),
    "g2": ("organizer", "organizer"),
    "g3": ("owner", "owner"),
    "g4": ("cashier", "cashier"),
    "g5": ("other", "representative"),
}
ACTIONS = {
    "representative": {"terms", "counter", "accept_buyer", "overrun", "review", "dispute"},
    "organizer": {"logistics", "attendance"},
    "owner": {"terms", "counter", "accept_provider", "respond", "assign_cashier"},
    "cashier": {"service", "open", "order", "fulfill", "submit", "correct"},
}


class ScopeExamples(unittest.TestCase):
    def setUp(self):
        self.active = set(MEMBERS)
        self.grants = GRANTS.copy()
        self.locations = {("g3", "north"), ("g4", "north")}
        self.participants = {("g1", A), ("g2", A), ("g3", A), ("g5", D)}
        self.shifts = {("g4", "A")}

    def allows(self, user, membership, grant, dinner, action, *,
               workflow_ok=True, opposite_signer=None):
        # Only existing agreements. Subscription status is never an access grant.
        if not workflow_ok or membership not in self.active or grant not in self.grants:
            return False
        member = MEMBERS[membership]
        holder, role = self.grants[grant]
        if member.user != user or holder != membership or action not in ACTIONS[role]:
            return False
        if action in {"accept_buyer", "accept_provider"} and user == opposite_signer:
            return False
        if dinner.buyer == dinner.provider:
            return False
        if role in {"owner", "cashier"}:
            if member.org != dinner.provider or (grant, dinner.venue) not in self.locations:
                return False
            if role == "cashier":
                return (grant, dinner.session) in self.shifts
        elif member.org != dinner.buyer:
            return False
        return (grant, dinner) in self.participants

    def can_propose(self, user, membership, grant, venue):
        provider = {"north": "host", "south": "host"}.get(venue)
        holder, role = self.grants.get(grant, (None, None))
        return (membership in self.active and holder == membership
                and MEMBERS[membership].user == user
                and role in {"organizer", "representative"}
                and provider is not None and provider != MEMBERS[membership].org)

    def test_proposal_before_participant_exists(self):
        self.participants.clear()
        self.assertTrue(self.can_propose("jo", "organizer", "g2", "south"))
        self.assertTrue(self.can_propose("lee", "buyer", "g1", "north"))
        self.assertFalse(self.can_propose("lee", "buyer", "g1", "unknown"))
        self.assertFalse(self.can_propose("lee", "cashier", "g4", "north"))
        self.assertFalse(self.allows("lee", "buyer", "g1", A, "terms"))

    def test_free_buyer_and_existing_dispute_after_cancellation(self):
        self.assertTrue(self.allows("lee", "buyer", "g1", A, "accept_buyer"))
        self.assertTrue(self.allows("lee", "buyer", "g1", A, "dispute"))
        self.assertTrue(self.allows("pat", "owner", "g3", A, "respond"))
        self.assertFalse(self.allows("pat", "owner", "g3", A, "accept_buyer"))

    def test_organizer_has_no_commitment_authority(self):
        self.assertTrue(self.allows("jo", "organizer", "g2", A, "attendance"))
        self.assertFalse(self.allows("jo", "organizer", "g2", A, "accept_buyer"))

    def test_same_user_cannot_mix_memberships_or_borrow_identity(self):
        self.assertFalse(self.allows("lee", "cashier", "g1", A, "terms"))
        self.assertFalse(self.allows("lee", "buyer", "g4", A, "order"))
        self.assertFalse(self.allows("sam", "buyer", "g1", A, "terms"))

    def test_named_agreement_required_even_for_same_parties(self):
        self.assertFalse(self.allows("lee", "buyer", "g1", B, "terms"))
        self.assertFalse(self.allows("pat", "owner", "g3", B, "terms"))

    def test_invalid_participant_cannot_cross_company_or_location(self):
        self.participants.update({("g1", D), ("g3", C)})
        self.assertFalse(self.allows("lee", "buyer", "g1", D, "terms"))
        self.assertFalse(self.allows("pat", "owner", "g3", C, "terms"))
        self.assertTrue(self.allows("sam", "other", "g5", D, "terms"))

    def test_cashier_needs_both_shift_and_location(self):
        self.shifts.add(("g4", "C"))
        self.assertTrue(self.allows("lee", "cashier", "g4", A, "submit"))
        self.assertFalse(self.allows("lee", "cashier", "g4", B, "service"))
        self.assertFalse(self.allows("lee", "cashier", "g4", C, "order"))
        self.assertFalse(self.allows("lee", "cashier", "g4", A, "terms"))
        self.assertFalse(self.allows("lee", "cashier", "g4", replace(A, provider="other"), "order"))

    def test_reassignment_and_revocation(self):
        self.shifts = {("g4", "B")}
        self.assertFalse(self.allows("lee", "cashier", "g4", A, "order"))
        self.assertTrue(self.allows("lee", "cashier", "g4", B, "order"))
        self.active.remove("cashier")
        self.assertFalse(self.allows("lee", "cashier", "g4", B, "order"))
        self.assertTrue(self.allows("lee", "buyer", "g1", A, "terms"))
        del self.grants["g1"]
        self.assertFalse(self.allows("lee", "buyer", "g1", A, "terms"))

    def test_workflow_and_separate_signers(self):
        self.assertTrue(self.allows("pat", "owner", "g3", A, "accept_provider"))
        self.assertFalse(self.allows("pat", "owner", "g3", A, "accept_provider", opposite_signer="pat"))
        self.assertFalse(self.allows("lee", "buyer", "g1", A, "accept_buyer", workflow_ok=False))

    def test_no_audit_or_unknown_action(self):
        for grant, (membership, _) in self.grants.items():
            for action in ("audit", "unknown"):
                self.assertFalse(self.allows(MEMBERS[membership].user, membership, grant, A, action))


if __name__ == "__main__":
    unittest.main()
