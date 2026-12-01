# SVDEX source and local review evidence

Archived context. For the current entry points and open work, see the
[documentation index](../README.md).

Review baseline: SVDEX `6bc81aa` on the independent-profile branch and
`svdex-data` `0abd8e5`. Findings, decisions and implementation status live in
the [review backlog](../review-backlog.md). This file records the boundaries
actually traced and the strength of the evidence for each result.

The tracked source inventory contains about 7,300 lines of theme/UI code, 4,300
lines in the Discourse plugin, 4,200 lines of deployment, tooling and CI, and
5,200 lines of tests and verification in the application repository. The exporter
repository has about 680 lines including tests and publishing. This review traces
the custom feature paths through these layers. It does not represent a line-by-line
reading of all tracked files, an audit of upstream Discourse, or a verification of
live production and AWS state.

## Feature coverage

| Area | Entry points and responsibilities inspected | Findings and limits |
| --- | --- | --- |
| Navigation and feed | Sidebar links, navigation-item transformer, category heading, Filter triggers, search routing, catalog tabs, native topic query filters and list serializers | Confirmed the mobile heading rule and the opposing browser assertion. Recorded the Calendar search transition and local API pagination evidence. Need direct visual check of Events notifications with a member. |
| Products and Pre-sales | Native topic and composer integration, pre-sale link validation, public Products query, stage calculation, native post likes, directory loading, filtered pagination and sortable table | Reviewed the path from native topics to product cards. Current Shipping fallback and one-campaign link are source findings. Live reordering after an upvote needs a product choice. |
| Offerings and securities | Parent/public/private scope, latest versus directory query, topic custom fields, instrument presentation, native moderation, company-tag issuer mapping and bid CTA | Publisher and bid issuer-change interaction needs a focused local case. The API count issue is established for three categories. Evidence for everyday browser impact is still needed. |
| Companies, Funds and People | Hosted account-backed directory endpoints, native visibility/options, staff fields, independent controller/model and prototype directory, profile links, member intake and summary links | The two identity models remain distinct. Reviewed search, filters, paging, profile linking and sourced facts. Candidate growth and duplicate identity constraints stay separate from visual cleanup. |
| Interest, bids and member history | Form gates, money normalization, owner reads/writes, review drafts, verification, consent and aggregate scopes, storage constraints, history redaction and withdrawal | Exact per-submission cents have source tests. Aggregate formatter limit reproduced. Consent presentation and bid terminology need decisions. No review requests, bids or interests were submitted through live user flows. |
| Discoveries and private access | Group hooks, staff attribution and merge history, public visibility, independent targets, category metadata restrictions, access form link, native secure draft authorization | Followed staff versus public endpoints and reviewed native checks for permission boundaries. Live questionnaire submissions, email delivery and hosted S3 behavior are separate operational checks. |
| Public content proposals and imports | GitHub editor fallback, in-site proposal form, login and feature flags, file validation and compare-and-swap, catalog snapshots, importer, reviewed publication workflow and shared deployment lock | Identified file/schema mismatches and installer gap. GitHub proposal and hosted delivery were inspected in source. No GitHub or AWS write was used for verification. |
| Exporter and SQLite | Guest client, category/tag/topic traversal, reply completion, record allowlists, snapshot/removals, loader, publishing order and workflow | Read the Python implementation and its fixture suite. Snapshots intentionally observe public state across multiple requests. Concurrent-content behavior and current public release freshness are separate checks. |
| Packaging, releases and local tools | Native check selection and source-check entry point, preview PR resolution, exact-tree staging receipt, production package, host backup/rebuild/theme import, content sync, dev watcher lifecycle | Scoped the recovery and cleanup gaps from the scripts. Existing staged restore evidence belongs to its recorded revision. No new hosted rehearsal occurred. |
| Test coverage | Source test suite, native runner and selected scenario assertions, browser flag/filter and layout assertions, exporter fixtures | Browser tests exercise several member/guest behaviors but contain a counter-spec for UI01. Test results below apply to their actual checkout and environment. |

## Direct reproductions and code anchors

- Earlier local browser review at 375px showed Offerings and Pre-sales inline
  with Latest, while Products, Events and Discussions had a dedicated title row.
  [Heading component](../../frontend/discourse-interface/javascripts/discourse/components/svdex-category-heading.gjs)
  and [browser assertions](../../test/browser/navigation.spec.js).
- The local Latest JSON responses for Public offerings, Pre-sales and Products
  returned totals 5, 2 and 2 on page 0, and zero for page 10 with the same filters.
  Events' attempted Latest request did not establish the equivalent result.
  [Topic count serializer](../../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/topic_discovery.rb).
- Calling the current USD formatter with an aggregate of `9007199254740992` cents
  returns an em dash. PostgreSQL sums multiple valid individual amounts without
  applying the per-row maximum to the result.
  [Formatter](../../frontend/discourse-interface/javascripts/discourse/lib/svdex-financial-format.js)
  and [aggregate query](../../deploy/discourse/plugins/discourse-svdex/app/models/discourse_svdex/interest_indication.rb).
- Product vote state updates inside the vote component. The directory fetches and
  sorts rows independently of those updates.
  [Vote component](../../frontend/discourse-interface/javascripts/discourse/components/svdex-product-upvote.gjs),
  [directory component](../../frontend/discourse-interface/javascripts/discourse/components/svdex-product-directory.gjs)
  and [product directory query](../../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/product_directory.rb).
- Reviewed import schema accepts kind-scoped identity, while the independent
  database uses a unique slug across all kinds. The fund vintage upper limit
  differs between file and runtime validators.
  [Catalog validation](../../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/prototypes/public_catalog_document.rb),
  [profile schema](../../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/prototypes/company_profiles.rb)
  and [runtime validation](../../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/organization_metadata.rb).
- The upgrade package includes the importer. The preserving upgrade copies a
  subset of its runnable files, and the importer is absent from that copy list.
  The separate sync process expects the file in the shared release directory.
  [Package](../../scripts/prepare-discourse-production.rb),
  [upgrade](../../deploy/discourse/aws/upgrade-release.sh)
  and [content sync wrapper](../../deploy/discourse/aws/sync-public-catalog.sh).

## Validation results

- Application source/configuration checks and 64 source tests passed in the preceding
  backlog verification on the same source revision. The exporter fixture suite
  also passed all 10 tests on `0abd8e5`.
- The full local Discourse suite ran 42 groups. Forty passed. The marketplace and
  company-update groups stopped at outdated Home feed expectations. Both groups
  passed in temporary copies with only those expectations changed, including the
  later access-loss, withdrawal and update-isolation assertions. The checked-in
  tests were later corrected as recorded under E21 below.
- A mocked exporter publication returned the previous valid snapshot during the
  public verification step. The publisher proceeded to request deletion of an old
  asset. The check used two temporary snapshots and stubbed every GitHub operation.
- The browser suite ran across 1280px, 900px, 375px and 320px. In installed
  Chrome, 46 checks passed and three desktop-only scenarios were skipped in
  other projects. Seven cases encountered capture, launch or timeout failures.
  All seven passed when rerun using Playwright's pinned Chromium shell.
- A disposable signed-in account confirmed the mobile Events layout on Upcoming
  and Calendar. At 320px and 375px, the title was on its own row. Filter was
  38px tall and the adjacent notification and Add buttons were 34px tall.

## First mobile iteration

Offerings and Pre-sales now put the title and count on their own mobile row.
The eight focused browser cases passed at 320px, 375px, 900px and 1280px.
In a signed-in check, Events Upcoming and Calendar showed matching 38px
notification, Filter and Add buttons at both phone widths. The notification
menu opened and the title stayed on its own row. The 64 application source tests
passed after the heading and test changes. The final Events selector was verified
in the browser and the generated stylesheet check passed.

## Issue reconciliation

The application repository search returned two open issues. Both describe earlier
designs than this branch. [Issue 10](https://github.com/ahe6/svdex/issues/10)
requests a mixed Products feed and a pre-sale chip. [Issue 11](https://github.com/ahe6/svdex/issues/11)
requests shared Activity tabs and Upcoming/Past Events. The exporter repository
search returned no open issues. E23 records the decision to reconcile the
application issues with the intended design.

## Remaining review coverage

- Read-only member history states, draft recovery, keyboard focus and light/dark
  contrast across features. Compare the account-backed and local independent
  directory behavior where both paths exist.
- Fault injection for hosted release phases, clean installation and interruption
  recovery, and a current reviewed end-to-end staging import run.
- Representative-size directory/feed benchmarks and exporter pagination churn
  tests. Existing small-fixture checks support correctness on those fixtures.
- A file-by-file audit of residual UI styling, ancillary local tooling/bootstrap
  and every test case would be a separate pass. The feature table identifies
  where this review followed the behavior in depth.

## Items retired from the active queue

| ID | Status | Finding | Result |
| --- | --- | --- | --- |
| UI01 | Done locally | Offerings and Pre-sales shared their title row with the mobile toolbar. Both now put the title and count above the controls. | Both views of each page passed layout checks at 320px, 375px, 900px and 1280px. |
| UI02–UI03 | Done locally | Filter and search varied across feeds and directories. | Filter uses a text label and caret throughout. Mobile uses a search button beside Filter. Checked at 320px, 375px and desktop widths. |
| UI12 | Done locally | New buy and sell interest shared wording with private submissions. | New topic drafts go to public Interest with a direction tag. Existing private records are available in My Interests, and restricted offerings use the private form. |
| UI10 | Done locally | The Events notification and Add buttons were 34px tall next to a 38px Filter button. All three now match. | Signed-in checks show 38px controls on Upcoming and Calendar at 320px and 375px. The independent title row and notification menu both work. |
| UI11 | Done locally | The browser tests previously expected inline Offerings and Pre-sales headings on mobile. | The updated tests require the stacked heading on mobile and inline alignment on desktop in both catalog views. All eight passed. |
| E19 | Done | The old product overview described an earlier sidebar and combined catalog navigation. | Replaced it with the product and code map. The older behavior descriptions are archived. |
| E21 | Done locally | Two native checks expected Home to exclude Discussions. | Updated the assertions to match the feed. All 42 native groups passed, including the rest of the access and company update scenarios. |

E09 was a general documentation maintenance reminder. The repository guide now covers it.
