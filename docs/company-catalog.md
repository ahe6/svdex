# Reviewed company facts and corrections

Use the [directory format](../directory/README.md) for company files and
[public content sync](public-content-sync.md) for proposals and imports. A
reviewed file supplies the named public facts. Discourse keeps the profile ID,
logo, account link, publication settings and operational history.

On the independent profile, **Suggest changes** uses the public proposal flow
when catalog publishing is ready. Review contributors' sources and the proposed
file before publication. Use the [local import preview](public-content-sync.md#local-commands)
to check the changes against the database.

## Recover an earlier private correction

Staff can prepare a candidate JSON file from a correction already in the older
private inbox. Stop the local watcher, then run:

```sh
bash scripts/export-company-correction-local.sh TOPIC_ID
```

The command writes `work/company-corrections/TOPIC_ID.json`. It checks the base
revision and leaves public facts unchanged. Review the candidate and submit the
ordinary file PR. Publish only the approved public facts and sources.

See the [older implementation notes](history/company-catalog-iterations-2026-11.md)
for the original validation and intake design.
