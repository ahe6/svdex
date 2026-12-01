# SVDEX backlog

Start with the running feature and current source. Check whether an item has
changed since it was recorded, especially on the independent-profile branch.
[Review evidence and completed items](history/review-evidence-2026-11-21.md)
record the earlier checks. This page tracks open work.

## Pick up next

- For independent profiles or hosted content sync, use the decisions below.
  Those changes have their own migration and release prerequisites.
- Rehearse the preserving upgrade on closed staging after a current, reviewed
  candidate passes CI. Draft PR #15 still targets the older extensibility branch.
  Keep the account-backed routes until the reviewed mapping and reconciliation
  confirm the independent directory and exporter can take over.

## Product decisions

| ID | Choice | Proposed direction | Affected items |
| --- | --- | --- | --- |
| D02 | Mobile directory facts and profile ordering | Select a short initial fact set for each entity type; put full facts on profiles and unavailable details lower down. Preserve unknown versus zero. | UI05, UI06 |
| D03 | Desktop directory comparison columns | Choose the default visible columns and how users access additional ones. | UI07 |
| D04 | Mixed Home feed identification | Add small content-type labels; choose wording and placement without duplicating existing category metadata. | UI04 |
| D06 | Canonical entity identity and representation | Decide whether independent profiles replace account-backed entities. Define staff publication, optional participation accounts, claim authority and multiple representatives. Linking an account alone must not imply verified ownership. | A01–A05 |
| D07 | Existing financial and discovery records | Define explicit old-to-new mappings, duplicate/conflict handling, offering issuers, consent preservation and rollback. Do not automatically add both identity models' totals together. | A02, A03 |
| D08 | Public dataset compatibility | Choose stable entity identifiers, account associations, old-ID mappings and schema-version policy. Preserve source links and removal semantics. | A04 |
| D09 | Financial history and retention | Decide whether revisions of amounts, terms and consent must be reconstructable, plus retention/anonymization rules. | A06; prior R11 |
| D10 | Ownership of release-time settings | Classify settings as bootstrap defaults, explicit migrations or continuing security assertions; identify which administrator edits should persist. | E04; prior R13/RF03 |

## UI and user flows

| ID | Status | Finding | Completion criteria |
| --- | --- | --- | --- |
| UI04 | Decision D04 | General intentionally hides category and tag metadata. In the mixed feed, an interest post and a structured listing can look alike until the reader opens them. | Decide whether a small cue for structured listings or interest posts helps readers scan the feed. Compare at desktop and phone widths. |
| UI05 | Decision D02 | Companies and Funds have compact phone layouts. People still shows Age and All-Time Money when both are unknown, and the Current affiliations column truncates “SVDEX Opportunity Fund I” at 320px. | Decide which facts belong in the People summary. Keep undisclosed distinct from measured zero and make affiliation names readable or available through their links. |
| UI06 | Decision D02 | Independent company profiles place unavailable fields above useful offerings/updates. The mobile SVDEX profile pushes offerings below the first screen. | Order disclosed facts and useful content deliberately; preserve access to unavailable-field labels and keep buy/sell actions understandable. |
| UI07 | Decision D03 | At 1440px with the sidebar open, the company table requires horizontal scrolling to reach Location/Open offerings. The scrollbar works; this is a comparison-design choice. | Default comparison columns fit the agreed target width; additional facts remain discoverable and accessible. |
| UI13 | Deferred | The mobile calendar now shares the date row with List and New Event. The compact month grid remains available with native event links. | Revisit month-cell labels if users have difficulty finding an event. |

## Architecture and public data

| ID | Status | Finding | Completion criteria |
| --- | --- | --- | --- |
| A01 | Decision D06 | Local independent profiles separate curated entity identity from native login accounts; documented production behavior remains account-backed. | Record the canonical model, publication/representation rules, schema constraints and staged migration/rollback design. Keep native authentication and topic permissions. |
| A02 | Decision D06/D07 | Legacy company-wide interest on independent profiles targets profile IDs, while offering-linked records and private bids resolve account-backed issuers. The same named company can therefore lead to different stored targets/totals. | Map offering issuers and financial targets explicitly; reconcile historical rows and consent without double-counting; test no-account entities, ambiguous issuers, unlink/deletion and lost access. |
| A03 | Decision D07 | Discovery supports both old and independent targets, but a production conversion must preserve original attribution and audit history. | Define mappings and duplicate handling; preserve contributor provenance, visibility, original identifiers and rollback. |
| A04 | Decision D06/D08 | `svdex-data/dataset.py` still exports account-backed directories, user IDs and `/u/…/summary` URLs. It does not yet export the independent profile model. | Specify and implement the migration contract; verify stable identities/associations, public visibility, pagination and removals; document compatibility. |
| A05 | Partly covered | The directory filters names in the database, batches listing counts and affiliations, and loads full profiles only for the selected page. Both tables have checks beyond 500 records. | Measure derived market and financial sorting at launch-scale data volumes before using the independent directory in production. |
| A06 | Deferred until D09 or transactional expansion | Financial submissions update current rows rather than retaining immutable revision history. | Resolve D09 before implementing history; define edit/withdraw/expiry/consent events and retention behavior together. Avoid policy changes disguised as refactoring. |
| A07 | Deferred until independent backend promotion | Public content sync is prepared against local independent profiles; hosted AWS delivery is documented as not yet verified end-to-end. | Promote reviewed schema/backend, verify closed staging import/conflicts/rollback, then separately authorize and validate hosted delivery. Preserve public-file versus private-operational-data ownership. |
| A09 | Medium · Confirmed in source | Offline fund validation accepts vintage years through 2500 while the runtime accepts years through 2200. A reviewed bundle can pass file validation and fail database import. | Use one agreed range in both paths and test the boundary before hosted publishing. |

## Engineering follow-ups

| ID | Status | Work and completion criteria |
| --- | --- | --- |
| E01 | Ready | The Companies controller still mutates the supplied request params, and the My Bids template has no consumers for the old filter UI or `editLabel`. Copy the request params and remove the unused presentation code while preserving history pagination and API filter support. (Prior RF01) |
| E02 | Investigate | Offering serialization still resolves company-tag visibility per listing row. Measure realistic mixed feeds, batch within request scope where justified, and compare guest/member/staff output. No global authorization cache. (Prior R06/RF02) |
| E03 | Investigate | Benchmark existing directory visibility, People associations and discovery history beyond small query-count checks. Include A05 when evaluating the independent implementation; preserve privacy-aware totals. (Prior R10/RF07) |
| E04 | Decision D10 | Inventory release configuration writes, then implement agreed ownership and rerun/customization checks without weakening permissions/moderation. (Prior R13/RF03) |
| E05 | Investigate | Complete the native integration/override map and removal conditions. Before changing the core pin, rehearse an actual upgrade on isolated data; fingerprints alone are not compatibility evidence. (Prior R07/RF04) |
| E06 | Partly covered | Browser CI includes a desktop member scenario for Chat, directory interest and opening the offering/pre-sale composers. Native checks cover withdrawal after access loss. Remaining browser cases are the lost-access confirmation, edit/draft resume and mobile member composer. Request specs are outside the listed CI commands. (Prior R08/R09/RF06) |
| E07 | Confirmed in the local API | With the same filters, local page 0 returned totals of 5 for Public offerings, 2 for Pre-sales and 2 for Products. Page 10 returned no rows and a total of 0 for each. The serializer reads the total from the first topic. Determine whether normal navigation displays the wrong count before choosing a UI or API correction. Events shares the serializer, but its attempted Latest request returned HTTP 400 and needs a separate check. (Prior R12) |
| E08 | Deferred to related field changes | Keep instrument types, field limits, money units and API validations aligned with narrow contract checks. Preserve separate bid/interest consent and workflow rules. (Prior RF05) |

| ID | Status | Finding | Completion criteria |
| --- | --- | --- | --- |
| E10 | Obsolete | The custom product directory and its inferred shipping status were removed. | Existing product and pre-sale topics retain native posts and campaign terms. |
| E11 | Obsolete | The custom ranked product table was removed. | Native topic reactions still work on existing posts. |
| E12 | Medium · Reproduced in formatter | Each indication amount fits in an exact JavaScript integer. Their SQL sum can exceed that range, after which the directory formatter shows a dash. | Define an exact aggregate transport and matching display behavior. Test totals that cross the boundary and retain existing individual edit behavior. |
| E13 | Medium · Confirmed in source | When public totals are enabled, the legacy interest editor requires aggregation consent. The checkbox bundles nonbinding acknowledgement and consent to future aggregate inclusion. The server already distinguishes the two cases. | Decide whether a private-only option belongs in the UI. Preserve the existing server consent rules until the choice is made. |
| E14 | Medium · Investigate on local fixtures | An offering edit derives the issuer again from current tags and writes it back to an existing bid. First adoption of a reviewed security can preserve the old issuer tag while adding the new one. Both cases need explicit issuer-change behavior. | Reproduce tag correction with existing rows. Choose whether to preserve, invalidate or explicitly reconfirm issuer changes, and keep operational tags independent of issuer tags. |
| E15 | Local check passed | The preserving installer now installs and checksums the catalog importer at the path used by content sync. | Verify the staged data-only delivery alongside A07. |
| E16 | Local failure checks passed | Partial upgrade failures retain the last verified release marker, and retries preserve the original recovery point. The paired theme source install restores both sources if a swap fails. | Rehearse recovery on closed staging before relying on the release receipt. |
| E17 | Partly resolved | Staging setup now streams the administrator password to the isolated runner. Work directories still accumulate across code deploys. | Inventory durable rollback assets separately from disposable downloads, and test failure cleanup. |
| E18 | Medium · Confirmed in source | The public exporter puts topic enumeration, per-topic fetching and directory pagination into one non-atomic collection. It verifies requested post IDs, but ordinary changes during offset pagination can still move rows across pages and make a removal misleading. | Reproduce benign catalog churn with a fixture and choose a clear policy for inconsistent runs and one-snapshot removals. Keep the guest-only collection boundary. |
| E20 | Medium · Confirmed in source | Hosted Open offerings filters overlap. “No” includes organizations without a visible company tag, and “Undisclosed” includes the same organizations. The independent directory supports only yes/no and turns missing links into zero. | Decide whether “No” means an observed zero or includes unknown. Align option names, display, filtering and counts on both directory paths. |
| E22 | Medium · Reproduced with a fake release | A mocked stale public download passed snapshot validation, and the publisher proceeded to request deletion of that older snapshot’s assets. | Require the public manifest to identify the expected release before cleanup. Exercise delayed or stale reads in a publisher test. |
| E23 | Removed locally | The Products chip in #10 and the product-specific parts of #11 are superseded. #32 removed the Products and Pre-sales setup, authoring, display, and catalog publishing code. | Check the remaining Feed sorting and Events list, calendar, and period behavior on the release candidate. |
