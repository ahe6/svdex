# Local and remote development

## Local runtime

`npm run doctor` checks prerequisites and Docker connectivity without changing
your machine or reading credentials. Start with it when setup fails.

Use `npm run setup` for an initial installation and `npm start` to start the
existing forum/mail containers. `npm run stop`, `npm run status` and
`scripts/discourse-local.sh logs` operate on that same local instance. The forum
binds to localhost:4080 and Mailpit to localhost:4081. Development email is
captured, not relayed. Native login works without production OAuth credentials.

The upstream Docker checkout and private administrator credentials live in
ignored `.data/`. Forum/uploads/log/mail data live in named Docker volumes.
Setup pins Discourse and discourse_docker to reviewed revisions; source checks
keep those aligned with production configuration and upstream contracts.
Changing the config pin does not rebuild an already running instance.

Do not reset the database or delete volumes to apply a theme change. Fixture and
configuration commands are local-only, not production release operations.

## Updating code

Run `npm run dev` for day-to-day UI changes. It imports saved theme changes,
regenerates the stylesheet when needed and asks the browser to reload. Reload
an already-open tab once when starting the watcher. Use `npm run ui:sync` for
a one-off theme update.

Stop the watcher with Ctrl-C or `npm run dev:stop` before native checks or
manual imports. The stop command waits for shutdown. `npm run dev:status`
reports whether this checkout owns a watcher.

| Change | Local command or procedure |
| --- | --- |
| Theme components or styles | `npm run dev` |
| Full theme configuration | `npm run sync:themes` |
| Appearance, branding and full theme configuration | `npm run sync:styles` |
| Plugin migrations or client routes | `npm run sync:plugin` |
| Initialize independent directory fixtures on an older local forum | `scripts/discourse-local.sh independent-profiles` |
| Refresh local examples | `scripts/discourse-local.sh fixtures` |

For a Ruby-only update on the local forum, copy the plugin and restart the web
process. Use the full sync command if the change adds files that need asset
compilation, removes files or changes schema.

```sh
docker cp deploy/discourse/plugins/discourse-svdex/. miscdex-forum:/var/www/discourse/plugins/discourse-svdex/
docker exec miscdex-forum sv restart unicorn
```

`npm run sync:plugin` reapplies local offering configuration. A spacing change
only needs the UI watcher.

## Verification

```sh
npm run check
npm run check:discourse -- --list
npm run check:discourse -- feed-views
```

The source/package check needs Node, Ruby, Python and Bash. The native check uses
the installed local Discourse and its fixture accounts to exercise permissions,
moderation, directories, financial records, theme compilation/export/import and
upstream contracts. It rolls back its own test records and restores temporary
settings. Do not review the browser concurrently with native theme/flag tests.
Review affected desktop/mobile screens afterward.

Run `npm run check:discourse -- --list` to list available focused checks, then
pass one or more names while iterating. The local-host guard still runs first.
No arguments means the full suite; CI and releases use that default. The focused browser suite (`npm run check:browser`) checks guest entry points,
private-access links, filters and responsive overflow after the native suite. It
retains review screenshots in CI. Install its pinned local browser with
`npx playwright install chromium --only-shell`. One desktop member scenario covers opening
composers. Mobile member composition, draft resume and visual quality still need
review.

The source workflow runs lightweight checks. `native-discourse.yml` builds a
fresh pinned forum and runs the native suite for public contribution PRs and
manual runs. It uses isolated GitHub runners without deployment credentials.
A local test pass is separate from the native CI result.

## Troubleshooting

- If Docker is unavailable, start the engine and run `npm run doctor`.
- If the forum fails to load, check `npm run status` and
  `scripts/discourse-local.sh logs`. Redact logs before sharing.
- For a stale preview, reload the browser tab and check `npm run dev:status`.
  If the watcher reports a compilation error, fix the source and save again.
- If an independent directory fails with a missing schema on an older install,
  use the [local profiles setup](independent-company-prototype.md#set-up-the-local-experiment).

## Remote Linux development

Use the same pinned Docker setup on a dedicated Linux machine. No cloud account
is required for local development. For a remote machine, forward loopback ports
4080/4081 privately through SSH or an editor remote connection. Keep forwarded
ports private; the captured mail and generated local administrator are sensitive.
Do not open them with a public security-group rule or public tunnel.

Each developer needs an isolated Docker host/volumes because the current tooling
uses fixed container names and ports. Shared multi-tenant development, a
Codespaces/devcontainer bootstrap has not been implemented or verified.
Native CI uses a separate disposable GitHub runner for each run. No extra development host is provisioned by these scripts.

## Production

[Production operations](../deploy/discourse/PRODUCTION.md) describes packaging,
paired theme/plugin upgrades, policy publishing, feature flags and verification.
Local commands never deploy. AWS sign-in and live inspection are separate from
local source checks. Contributors do not need access to production accounts,
financial data, cloud credentials or external questionnaire responses.
