# Private capacity reviews for interest

Implemented locally; not deployed. This is a credibility filter for nonbinding
interest, not an accreditation decision, commitment, reservation or execution system.
No existing account is automatically verified and no reviews are imported from GitHub.

## Data and ownership

`svdex_interest_verifications` holds private staff records with subject account,
USD amount in exact cents, check date, expiry date, reviewer and evidence reference.
Buying capacity is account-wide. Sell reviews require a typed company/fund target
and a description of the holding and authority checked. Account-backed organizations
and independent company profiles have distinct target types even when IDs coincide.
Do not store bank credentials or statement contents in the reference field; retain
evidence in the native private verification conversation once protected uploads
have been enabled and tested, or in an agreed external private channel.

Admin → Users → the investor's details contains Interest verification. Staff record
an amount, dates and a private evidence reference. Seller reviews also require the
holding and its company/fund. The form defaults expiry to 90 days; staff must choose
an expiry no more than a year after the check date. Expiry dates use the server's UTC
date, inclusive. Public data files and profile/user serializers expose no review
amount, evidence reference or staff history. Owners see their own dated limit in
the signed-in interest form; evidence references and the administrative history are
staff-only.

A replacement appends a new review and supersedes its predecessor. Revocation is
recorded, not deletion, and never reactivates an older higher limit. A new review
with bad input cannot invalidate the existing one. The native staff log records
review/revocation IDs without copying private evidence or capacity amounts into it.
Native backups include the table. Subject-account deletion cascades its records,
consistent with existing interest retention; reviewer deletion clears the live link
while retaining the original reviewer ID. Verification is not transferred by public
file changes, profile linking or changing organization type.

## Public totals

Public aggregation requires all existing disclosure rules **and** a current review
covering the whole indication: consent, permitted public origin, current verification
and sufficient amount. The existing expiry/withdrawal logic still governs active
interest. Over-limit indications stay privately saved and are excluded in full;
they are not truncated to the reviewed amount. Revocation, expiry and lower limits
immediately affect directory amounts, sorting/ranges, profiles and offering-scoped
interest sums through the same aggregation scope.

A person may express alternative buy interests in several companies up to the same
reviewed capacity. These amounts are not reservations and must not be presented as
distinct available capital summed across the site. Sell capacity applies only to
the reviewed company/fund and holding. Bids remain their existing separate private
workflow; this change does not approve bids or transactions.

Authorized internal staff preview, when public totals are disabled, can still show
unreviewed submissions for investigation. Its totals are not public verified totals.

## Member flow

Members can edit or withdraw eligible records in Private submissions on the
Private deals page. Members can save interest privately. The former document
intake and private-message request flow has been retired. Existing reviews stay
available to staff, and the same consent and capacity rules apply to any
enabled public aggregate totals.

On a public company-board bid or ask, members can choose to show a tier alongside
their name. A bid uses the member’s buying capacity. An ask uses a review for
that company’s holding. The badge displays a rounded-down threshold such as
`$500K+ verified`. Exact review amounts and evidence stay private. Each post
opts in separately. Closing the post or expiring, revoking, or replacing its
review removes the badge from the board.

## Validation

The native verification check covers private staff-only history, exact limits,
unverified saves, one-cent over-limit exclusion, consent, owner isolation,
retired member intake, company/fund scope, typed-ID collisions, replacement, expiry,
revocation and public response redaction. Automated checks roll back fixture
reviews. The manually run `setup-browse-content-local.rb` can also create
persistent synthetic reviews for its own reserved example accounts on
localhost:4080. Installation and release scripts do not run it.

Local validation on 2026-11-19: all 56 source tests passed, together with the
interest-verification, public-interest, independent-company, marketplace-flows,
my-interest and offering-bids native check groups. The staff review form, holding
selector and member modal were reviewed at desktop and 375px mobile widths.
The document-intake checks exercise every missing prerequisite and native request
text/permissions using an isolated requirements stub; they do **not** claim an
end-to-end S3 upload or direct-object authorization test. Subsequent real staging S3 checks are documented in
[Secure uploads](secure-uploads.md). Intake remains disabled until a matching
release, approved disclosure and retention decision are ready.
