# SVDEX production operations

## Current source and live state

These procedures describe the self-hosted SVDEX installation. They are not
credentials, authorization to operate svdex.com or a claim that a local clone has
been deployed. Contributors can develop and test without AWS access.

All live configuration, credentials, backup records and operator decisions remain
outside this repository. Use your own domain, verified sender, administrator and
private release input when adapting this installation. Do not copy a development
database or invented financial fixtures into a production service.

## Application structure

- Native Discourse supplies users/groups, categories/topics, moderation, tags,
  bookmarks, messages, Chat, Events, authentication and backups.
- Sidebar, Interface and Appearance are native themes/components. They ship with
  the backend plugin and are imported through native theme tooling.
- The plugin supplies validated company/fund facts, financial queries,
  serializers, private indications/bids and route declarations. A theme-only
  deployment cannot replace those functions.
- Company/fund accounts are native users classified by staff-managed groups.
  Their facts are native custom fields. Offering facts are native topic fields.
- Interest, bids and discovery attribution/audit records use plugin-owned tables,
  included in ordinary database migrations and backups. They do not implement order execution or settlement.

The [product and code map](../../docs/product.md) points to the UI entry points. Verify hosted behavior on the deployed revision.
[Maintenance](../../docs/discourse-maintenance.md) describes source ownership,
local checks and upstream compatibility guards. Historical setup prose should
not override these sources or current production records.

Production helpers resolve the administrator from the private container
`DISCOURSE_DEVELOPER_EMAILS` setting. The mail-event setup uses an explicit
`SVDEX_ADMIN_EMAIL` environment value; do not put personal addresses in source.

## Preparing a release

```sh
npm run check
bash scripts/discourse-local.sh appearance
npm run check:discourse
ruby scripts/prepare-discourse-production.rb \
  .data/discourse-production.json .data/discourse-production-release
```

Use a new output directory for each release. The private input must have mode
`600`; preparation refuses to overwrite output, embeds exact plugin bytes and
records source hashes and Git revision. Commit before generating the release and
verify `source_dirty` is false. No database or invented content is included. Installation `app.yml` contains
private mail credentials; never commit the generated bundle or configuration.

The private production configuration retains the live credentials and reviewed
immutable Discourse/discourse_docker revisions. The preserving release script
requires the same Discourse pin as the running host; an engine/version upgrade
needs a separate reviewed upstream upgrade procedure. Regenerate and test its
package, including upstream-contract checks; updating pins alone is insufficient.

## Upgrading the existing site

Use `aws/upgrade-release.sh` for an existing installation. Take an
uploads-inclusive native backup off-server first. The updater preserves the
private `app.yml` environment, rebuilds the pinned application, and applies the
sidebar, interface and appearance in one database transaction. It replaces the
complete theme source directories so retired modules cannot remain active.
Health, guest access policy and packaged source hashes must pass before the
verified deployment record advances.

Routine upgrades leave site settings, category and tag data, group membership,
badge definitions, and historical posts under native administration. Apply a
reviewed configuration migration explicitly when a release calls for one.
The older `configure-upgrade-production.rb`, `configure-marketplace.rb` and
`retire-information-pages.rb` scripts are available in the reviewed bundle
for their specific migrations. Fresh staging provisions through its own
bootstrap path.

Live smoke checks make read-only requests for public browsing, protected
categories and topics, financial history and the access request page. They
also check the invitation group and backup policy. CI and isolated staging
cover posting, review, ownership and preserved data with synthetic records.

The ordinary production updater also requires the existing Discourse version to
match the release pin. Changing `discourse_revision` does not make a routine code
deployment a supported core upgrade. Rehearse a core/database upgrade separately,
with backup/restore and extension-contract review, before changing the live pin.

Do not run local setup/fixture scripts on production. Do not run
`configure-production.rb` or `aws/install-release.sh` against the running site;
those are guarded fresh-install paths. Do not overwrite public access settings
with the closed defaults of a newly prepared installation bundle.

The live environment uses `DISCOURSE_LOGIN_REQUIRED=false` and
`DISCOURSE_ALLOW_NEW_REGISTRATIONS=true`. Environment values override native UI
settings. Changes to runtime environment require recreating the container through
the upstream launcher while retaining shared data. A normal theme import does
not require altering those values.

Before recording a successful release, verify the actual runtime source manifest
and database theme content. Smoke-test guest/member/staff views, public/private
category denial, company/fund filters and summaries, moderation, tags, and the
owner-only financial management page. Review desktop and narrow mobile layouts.
Real Google login, signup confirmation and password-reset email delivery require
live checks; local integration tests cannot establish those outcomes.

## Financial feature activation

These settings default off and production setup does not enable them:

- `svdex_interest_enabled`: nonbinding company/fund indication intake.
- `svdex_interest_staff_preview`: authorized staff record review.
- `svdex_interest_public_totals`: explicitly consented public aggregate amounts.

Publish the updated Privacy text for the actual enabled features using the
reviewed source hash and effective-date checks in `apply-site-pages.rb` before
enabling intake. Existing published policies are native staff-editable topics;
source edits alone do not publish them. The updated source covers Tally and
private bids. Preserve prior questionnaire responses if retained.

Public interest totals exclude expired/withdrawn records, legacy unconsented
records and restricted-origin indications. Bids never contribute to those totals.
Bids are private to the submitter and authorized staff with the separate flag;
company representatives do not automatically receive them. History/withdrawal
remain available after feature disablement or access loss, with inaccessible
source details redacted. Keep general interest, offering bids, group access and
accreditation verification as separate concepts.

The private-access questionnaire is now Tally, with manual review and native
staff-case archival. The older Google Form is retained; it is not the current
application entry point. Manual badge/group changes do not establish legal
eligibility for an offering.

## Recovery and operations

Native backups include uploads, custom fields, themes, plugin tables and consent
records. Off-server shipping and health/disk/backup-age alerts are implemented by
`aws/maintenance.sh`. SES delivery/bounce/complaint integration is in
`aws/configure-mail-events.py`. Confirm the currently installed schedules and
alerts during a release rather than assuming historical checks are still current.

Read `/var/lib/svdex/upgrade-state.json` during or after a failed upgrade. It
records the candidate revision, current phase, and recovery directory.
`/var/lib/svdex/deployment.json` records the last release that passed runtime
checks. The recovery directory holds the preceding image ID, private
configuration, and shared release files.

A failure while patching the configuration restores the previous `app.yml` if
the rebuild has not started. Retrying the same verified candidate reuses the
original recovery directory and, on staging, the pre-upgrade data fingerprint.
The installer rejects a different candidate while the attempt is still running
or failed. A recovery operator must reconcile the in-progress release before
starting another one.
After rebuild begins, capture the current database and uploaded files before
recovery. Compare applied migrations with the preceding version before
reusing its image. The supported retry is the same reviewed
`aws/upgrade-release.sh RELEASE_URI SHA256` command after correcting the
cause. If an applied migration requires the new schema, recover by rolling
forward to a compatible reviewed build. Restore earlier backups to an
isolated target to reconcile data created since the backup.

The theme source installer validates both archives before switching either one.
If one source switch fails, it restores the original pair. Database theme
imports run in one transaction.

## GitHub delivery

Trusted development revisions sent to staging run the preserving upgrade
against its existing database. A first install provisions the isolated site
and its synthetic preservation fixture. It produces a bootstrap receipt.
Subsequent upgrades compare the fixture before and after and record the
baseline commit and exact candidate tree. Production accepts upgrade
receipts. Install the updated staging entry point before using this gate.

For a previously initialized staging site, copy the reviewed
`staging-upgrade-data.rb` to the staging container and run it once with
`SVDEX_STAGING_UPGRADE_DATA=seed`. Its guards require closed registration,
login, disabled mail and an empty external questionnaire URL. The fixture
covers a restricted native attachment, a group relationship, an exact-cent
bid and indication, consent and discovery provenance. Routine upgrades
only read the fixture.

Merging is the production release decision. Production requires a host-written successful
staging receipt for the exact Git source tree, so a merge/squash commit can retain
its new commit ID while shipping identical reviewed files. Unstaged or changed
source is refused. Documentation-only changes do not trigger delivery. Stale
releases are refused if the branch has advanced. Deliveries are serialized per
environment. See [staging operations](STAGING.md).

The production job builds with `ruby scripts/prepare-discourse-production.rb
--upgrade artifacts/release`. This code-only package has no installation
credentials or environment settings. It cannot initialize a fresh host. The host
keeps its existing private environment, database, uploads and runtime engine pin.
Source-owned themes and bounded marketplace defaults are reapplied. Changing the
Discourse engine pin is a separate reviewed operation, not an automatic upgrade.

`aws/github-delivery.yml` adds the GitHub identity provider, a role restricted to
this repository's production environment, an exact-host deployment command and
receipt writes for the existing host role. It creates no compute resources.
Install `aws/deploy-approved-release.sh` as
`/usr/local/sbin/svdex-deploy-approved-release` (root-owned, mode 755) through an
operator session. The runner can upload encrypted code archives and read small
status receipts; it cannot read backups, credentials or arbitrary command logs.
The privileged workflow actions are pinned to reviewed commits.

Configure the production environment for deployment from `main` only, without a
required reviewer. Protect main with pull requests and required source/native
checks. Set its nonsecret variables `SVDEX_DEPLOY_ROLE_ARN`,
`SVDEX_ARTIFACT_BUCKET`, `SVDEX_INSTANCE_ID`, `SVDEX_STAGING_BUCKET`. Enable the
repository variable `SVDEX_DEPLOY_ENABLED=true` only after the host helper and
AWS stack are ready. Disable that variable to stop future automated deliveries;
it does not interrupt one already running. Forks need their own infrastructure
and environment configuration; they never inherit production access.

Each delivery checks the archive digest, takes an uploads-inclusive native
backup, verifies its encrypted off-server copy, upgrades, and performs production
smoke checks. The private host log is `/var/log/svdex-github-RUN-ATTEMPT.log`.
GitHub reads a nonsensitive receipt under `deployments/github/`. A timeout means
inspect the host before retrying. A build failure restores the previous image
and configuration. Failure after migrations/theme import needs operator review;
automatic database rollback is deliberately avoided. A single-host rebuild may
briefly interrupt service. Keep isolated restore tests current, especially before
engine upgrades. Delivery never publishes policy drafts or imports local fixtures.
