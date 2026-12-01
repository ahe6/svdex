# Independent profiles on the local forum

This experiment gives Companies, Funds and People their own directory records.
It loads only at `localhost:4080`. The older account-backed directories remain
available for comparison. The [backlog](review-backlog.md) tracks decisions
about profile identity, production migration and the public dataset.

| Directory | Independent | Account-backed |
| --- | --- | --- |
| Companies | [Companies](http://localhost:4080/companies) | [Legacy endpoint](http://localhost:4080/listings/company-directory.json) |
| Funds | [Funds](http://localhost:4080/companies?kind=funds) | [Legacy Users directory](http://localhost:4080/u) |
| People | [People](http://localhost:4080/person-directory) | [People](http://localhost:4080/people) |

## Set up the local experiment

`npm run setup` installs the independent directories. To add them to an older
local forum, stop the theme watcher and sync the plugin if its routes are
missing. Run the local installer, which restarts the web process after setup.

```sh
npm run dev:stop
scripts/discourse-local.sh independent-profiles
```

The plugin schema migration installs or adopts the independent-profile tables.
The local installer makes initial copies of existing facts. Rerunning preserves
edited profiles. For reviewed public facts, use the separate [catalog importer](public-content-sync.md#local-commands).
To check this path, run `npm run check:discourse -- independent-entities`.

## Code and data boundaries

- [Profile model and controller](../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/prototypes/company_profiles.rb)
  own profile identity, listing visibility, optional linked accounts and public facts.
- [Directory query](../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/prototypes/company_profile_directory.rb)
  serves the local tables. It orders lightweight candidates and loads full
  profiles for the requested 25-row page. Derived market sorting still needs
  measurement with a representative catalog.
- [Relationship code](../deploy/discourse/plugins/discourse-svdex/lib/discourse_svdex/prototypes/company_relationships.rb)
  connects independent profiles to interest and discovery records. Offering
  bids still use account-backed issuers. Existing records stay with their
  original targets.
- Native topic permissions apply to linked offerings and updates. Reviewed files
  own their published facts. Account links, publication controls, logos and
  private financial or discovery history remain in Discourse.

## Requirements for the directory cutover

Production still reads account-backed companies. The additive schema migration
can run before the route switch. It leaves legacy issuer references intact and
gives profiles a separately stored legacy account ID. That ID carries no authority
to represent the company or person and survives changes to the official account.

In the local forum or on closed staging, the Rails runner at
`plugins/discourse-svdex/script/stage_profile_cutover.rb` accepts a reviewed
JSON array on standard input. Each entry contains `legacy_user_id`, `kind`,
`slug`, and `name`. It defaults to preview. The report lists unpublished
profiles, legacy interest, bids, capacity reviews and discovery rows without
a mapping, and cases where the destination already has issuer-level interest
from the same holder on the same side or an existing discovery attribution. Set
`SVDEX_STAGE_PROFILE_LINKS=1` on the runner to persist the mappings on that
isolated environment. New profiles start unpublished. Existing names, public
facts, and official-account links are preserved.

Run the same guarded runner with `SVDEX_REHEARSE_PROFILE_REFERENCES=1` to
exercise the issuer-reference changes for a reviewed batch. It refuses
collisions and rolls back the entire transaction. Its report counts the
interest and discovery references moved in that transaction and the archived
offering bids and capacity reviews that still point to account IDs. Use
rehearsal and identity-link apply as separate runs.

Interest indications and offering bids use an issuer foreign key that
cascades when the linked account is deleted. Keep submitter identity separate
from issuer identity in the cutover. Verify indication IDs, amounts, consent,
withdrawals, offering links, discovery credit and profile URL aliases before
retiring the account-based directory. Offering topic IDs and native access
permissions continue to protect the original posts. The profile mapping rehearsal
is preparation for this switch. Transferring live market references, verifying
the published directory and public exporter against those references, and
enabling hosted catalog delivery remain explicit cutover steps.

[Earlier iterations and validation](history/independent-profiles-iterations-2026-11.md)
record how the experiment evolved.
