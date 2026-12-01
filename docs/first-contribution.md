# Your first contribution

Follow the [README setup](../README.md#develop-locally) on a dedicated Docker
host. Use `npm start` for a forum you already set up. Open
[the local forum](http://localhost:4080) and reproduce the behavior you want to
change. The [code map](product.md) points from features to their source.

## Change a screen

Run `npm run dev` while editing theme components or files in
`frontend/discourse-appearance/styles/`. Reload an already-open browser tab
once after starting the watcher. Check the affected view on desktop and narrow
mobile. If the preview stays stale, reload it explicitly. The watcher rebuilds
the generated stylesheet for you. Include it with the editable styles in a PR.

`npm run ui:sync` applies a one-off theme update. Stop the watcher with
`npm run dev:stop` before native checks or full configuration imports. See
[local operations](operations.md#updating-code) for the command for each change.

## Change a server feature

The plugin owns validation, authorization, records and migrations. Follow
[local operations](operations.md#updating-code) to reload Ruby or sync changes
that include migrations or client routes. Check the relevant guest, member and
staff behavior using local fixtures.

```sh
npm run check
npm run check:discourse -- --list
npm run check:discourse -- people-facts
```

The first command also works before Docker setup. Pick native checks from the
list for the feature you changed. A full native run takes no arguments.
[Operations](operations.md#verification) explains browser and native checks.

## Open a pull request

Describe the problem, change and checks. Add screenshots for a visual change
and list any relevant permission, migration or settings effects. Use public
examples or local fixtures in screenshots. For dependencies, see
[maintenance](discourse-maintenance.md) and preserve upstream attribution.

See [contributing](../CONTRIBUTING.md) for repository policy,
[cloud development](cloud-development.md) for remote work and
[public content sync](public-content-sync.md) for catalog corrections.
