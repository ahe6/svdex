# Discourse maintenance

See the [review backlog](review-backlog.md) for open work and the
[archive](history/README.md) for earlier reviews.

## Runtime boundaries

- `frontend/discourse-interface/`: client components, templates, controllers and
  routes. The initializer only checks that the backend is present and registers
  the feature integrations below.
- `frontend/discourse-sidebar/`: native sidebar links/order and native color-mode initialization.
- `frontend/discourse-appearance/`: ordered editable `styles/` modules and a
  generated `common.scss` distributed to the native theme. Run `npm run build:styles`;
  do not edit the generated file. No extra compiler runs in production.
- `deploy/discourse/plugins/discourse-svdex/`: permission-aware data queries,
  serializers, validation, financial records, hooks and client route declarations.
  This remains a custom-plugin installation, not a theme-only site.

The Interface integrations are grouped under `javascripts/discourse/integrations/`:

| Module | Responsibility |
| --- | --- |
| Discovery navigation | Native breadcrumbs, tag/filter navigation, Chat shell and discovery controls |
| Private access | Public onboarding choices and notice; never private topic authorization |
| Organization profiles | Company membership requests, directory choices and summary selection |
| Topic metadata | Compact category names and native tag color markers |
| Offering topics | Composer/first-post details, review details, topic rows and financial column |

Feature registration stays centralized and plugin-guarded. Generic native label/
Chat-entry behavior has its own Interface API initializer and remains usable
without the backend. Discovery tabs belong to the Interface integration, not Sidebar. Components perform rendering;
server controllers remain authoritative. Both Overview routes use the shared
`svdex-overview-directory` component, while their controllers choose their own
secured category sets. Ordinary native user and discussion views remain native.

`FinancialSubmissions` owns exact USD-cent parsing, active organization and
visible-offering checks, issuer matching for bids/history, and record state.
Indication and bid controllers retain their different consent rules, ownership,
expiry and aggregation behavior. Legacy offering-linked interest retains its
explicit company-tag validation; it shares the hidden/deleted-topic rejection.
Do not merge interest and bids merely because they share form controls.

## Local verification

Use `npm run dev` for ordinary UI edits. Before configuration imports or native
checks, stop the watcher. After a batch:

```sh
npm run dev:stop
npm run check
npm run sync:themes  # Interface/Sidebar changes; sync:styles for full appearance import
npm run check:discourse
```

The appearance command imports Sidebar and Interface before the parent theme.
It does not install new backend files. For Ruby-only plugin changes, copy the
plugin into the local container and restart Unicorn. New plugin client route
maps require rebuilding the plugin JavaScript and application assets as well.
Use the preserving production upgrade for a release, not local setup commands.

Run native checks after theme import and before the browser review. Native checks
include theme export/import and temporarily change feature flags in isolated
runners; concurrent UI review can therefore show transient state. Financial and
permission checks roll back their records and restore settings. Temporary UI
records should likewise be scoped and removed after review.

## Discourse upgrades

`deploy/discourse/upstream-contracts.json` records the reviewed native source
hashes for the components/routes/controllers we extend. The native suite fails
when those sources change or disappear. These conservative checks request review;
they do not prove semantic compatibility on their own.

Routine code delivery requires the existing core version to match the release
pin. A core upgrade is a separate maintainer operation; follow the rehearsal and
backup/restore plan in the findings log before changing that live version. Do not
remove the version guard merely to make a deployment pass.

On an upstream change:

1. Compare the changed native implementation with its named SVDEX integration.
2. Update our extension only as needed. The copied Chat shell should differ from
   native only by its Discussions navigation import and insertion.
3. Review and update the affected source hash and the recorded Discourse revision.
   Do not regenerate hashes merely to turn a failing check green.
4. Run source/native checks and desktop/mobile review of affected routes,
   including guest/member/staff permissions and plugin-absent behavior if relevant.

Checks read local Discourse sources; they need no remote fetch or credentials.
Add a contract entry when introducing another native class override or copied
shell. Prefer supported outlets and value transformers over copying templates.

## Releasing

See [production operations](../deploy/discourse/PRODUCTION.md). Commit paired
plugin/theme changes together, deploy a reviewed source revision, and keep
financial intake flags separate from presentation release. Native users, groups,
topics, fields, indications and bids all belong to ordinary Discourse backups;
there is no separate browser or external database to maintain for this feature.

## Directory and financial code

The [directory components](../frontend/discourse-interface/javascripts/discourse/components/)
own layout and filter presentation. The [directory query](../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/company_directory.rb)
owns filtering, counts and permission scope. Use typed bulk custom-field reads
for page facts. Keep partial batch results separate from the user's editable
custom-field cache. Measure a real directory request before changing query strategy.

| Field | Meaning |
| --- | --- |
| Company funding and valuation, fund AUM and fund size | Whole USD. Fund size, assets under management and fundraising targets are distinct. |
| Offering post-money valuation | Positive whole USD. A valuation cap is a different term. |
| Other authored offering terms | Bounded text. Preserve currency, ranges and qualifications. |
| Interest and bid amounts | Positive USD cents. Each workflow owns its consent, state and visibility rules. |
| Personal net worth | Sourced estimate with date and basis. |

The [product and code map](product.md) points to the account-backed directory and
the local independent-profile experiment. The [backlog](review-backlog.md)
records open migration choices.
