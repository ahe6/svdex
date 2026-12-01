#!/bin/bash
# Upgrade the SVDEX plugin/theme while preserving the running site's settings,
# credentials, volumes, pinned Discourse version and registration configuration.
set -euo pipefail
umask 077
exec 8>/run/svdex-upgrade.lock
flock -n 8
release_dir=$(mktemp -d /var/lib/svdex/upgrade.XXXXXX)
hostname=svdex.com
release_kind=upgrade
if [[ "${1:-}" == --staging ]]; then
  test -f /var/lib/svdex/staging-host
  test ! -f /var/lib/svdex/site-ready
  hostname=staging.svdex.com
  release_kind=staging
  cp -a "${2:?Pass the verified staging bundle}/." "$release_dir/"
else
  release_uri="${1:?Pass the private S3 release URI}"
  case "$release_uri" in s3://svdex-discourse-*/releases/*/release.tar.gz) ;; *) exit 2 ;; esac
  test -f /var/lib/svdex/site-ready
  test ! -f /var/lib/svdex/staging-host
  aws s3 cp "$release_uri" "$release_dir/release.tar.gz" --region us-east-1 --only-show-errors
  if test -n "${2:-}"; then
    [[ "$2" =~ ^[0-9a-f]{64}$ ]] || exit 2
    printf '%s  %s\n' "$2" "$release_dir/release.tar.gz" | sha256sum -c - >/dev/null
  fi
  tar -xzf "$release_dir/release.tar.gz" -C "$release_dir"
fi
python3 - "$release_dir/manifest.json" "$hostname" "$release_kind" <<'PY_PREFLIGHT'
import json, re, sys
path, hostname, kind = sys.argv[1:]
with open(path) as stream:
    manifest = json.load(stream)
if (manifest.get("hostname") != hostname or manifest.get("release_kind") != kind
        or manifest.get("source_dirty") is not False
        or not re.fullmatch(r"[0-9a-f]{40}", manifest.get("source_commit", ""))):
    raise SystemExit("Expected a clean SVDEX release for the target host")
PY_PREFLIGHT
# Reuse the original recovery point after an interruption. In particular,
# staging must compare to the pre-upgrade data, even if the app is now down.
recovery_dir=$(python3 - "$release_dir" <<'PY_RECOVERY'
import json, pathlib, re, sys
candidate = pathlib.Path(sys.argv[1])
manifest = json.loads((candidate / "manifest.json").read_text())
state_path = pathlib.Path("/var/lib/svdex/upgrade-state.json")
if state_path.exists():
    state = json.loads(state_path.read_text())
    if state["status"] in ("running", "failed"):
        if state["source_commit"] != manifest["source_commit"]:
            raise SystemExit("Resolve the unfinished SVDEX upgrade before deploying a different release")
        prior = pathlib.Path(state["recovery_directory"])
        if prior.parent != candidate.parent or not re.fullmatch(r"upgrade\.[a-zA-Z0-9]+", prior.name):
            raise SystemExit("Invalid upgrade recovery directory")
        previous = json.loads((prior / "manifest.json").read_text())
        if previous != manifest:
            raise SystemExit("Candidate differs from the recorded upgrade")
        print(prior)
        raise SystemExit(0)
print(candidate)
PY_RECOVERY
)
fresh=true
if [[ "$recovery_dir" != "$release_dir" ]]; then fresh=false; fi
if $fresh; then test "$(docker exec app printenv DISCOURSE_HOSTNAME)" = "$hostname"; fi
if [[ "$hostname" == staging.svdex.com ]]; then
  test -s "$release_dir/staging-upgrade-data.rb"
  staging_snapshot() {
    docker cp "$release_dir/staging-upgrade-data.rb" app:/tmp/svdex-staging-upgrade-data.rb
    docker exec -u discourse -e SVDEX_STAGING_UPGRADE_DATA=snapshot app bash -lc \
      'cd /var/www/discourse && bundle exec rails runner /tmp/svdex-staging-upgrade-data.rb' |
      awk '/^SVDEX_STAGE_SNAPSHOT / { print $2 }'
  }
  if $fresh; then
    test "$(docker exec app printenv DISCOURSE_DISABLE_EMAILS)" = yes
    test "$(docker exec app printenv DISCOURSE_LOGIN_REQUIRED)" = true
    test "$(docker exec app printenv DISCOURSE_ALLOW_NEW_REGISTRATIONS)" = false
    before=$(staging_snapshot)
    printf '%s\n' "$before" > "$recovery_dir/previous-data.txt"
  else
    before=$(cat "$recovery_dir/previous-data.txt")
  fi
  [[ "$before" =~ ^[0-9a-f]{64}$ ]]
fi
# Take recovery copies before the first live write. Ordinary upgrades only
# change application code and theme assets. Site configuration is explicit.
test -s "$release_dir/svdex-sidebar.tar.gz"
test -s "$release_dir/svdex-interface.tar.gz"
test -s "$release_dir/appearance/common.scss"
test -s "$release_dir/verify-production.rb"
test -s "$release_dir/import-public-catalog.rb"
shared=/var/discourse/shared/standalone/svdex-release
if $fresh; then
  docker inspect --format="{{.Image}}" app > "$recovery_dir/previous-image.txt"
  cp -a "$shared" "$recovery_dir/previous-shared"
  install -m 600 /var/discourse/containers/app.yml "$recovery_dir/previous-app.yml"
fi
previous_image=$(cat "$recovery_dir/previous-image.txt")

phase=patch
write_state() {
  python3 - "$recovery_dir" "$phase" "$1" <<'PY_STATE'
import datetime, json, pathlib, sys
directory, phase, status = sys.argv[1:]
state = pathlib.Path("/var/lib/svdex/upgrade-state.json")
manifest = json.loads((pathlib.Path(directory) / "manifest.json").read_text())
temp = state.with_suffix(".tmp")
temp.write_text(json.dumps(dict(phase=phase, status=status, source_commit=manifest["source_commit"],
    recovery_directory=directory, updated_at=datetime.datetime.now(datetime.timezone.utc).isoformat())) + "\n")
temp.replace(state)
PY_STATE
}
on_exit() {
  local code=$?
  trap - EXIT
  if (( code != 0 )); then
    if [[ "$phase" == patch ]] && [[ ! -e "$recovery_dir/rebuild-started" ]]; then
      install -m 600 "$recovery_dir/previous-app.yml" /var/discourse/containers/app.yml
    fi
    write_state failed
    echo "Upgrade failed during $phase. Recovery files: $recovery_dir" >&2
  fi
  exit "$code"
}
trap on_exit EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM
write_state running
# The host only needs Docker/Python/AWS CLI. Use Ruby from the pinned app image,
# without starting services or attaching the database/upload volumes.
docker run --rm --network none --entrypoint ruby \
  --mount "type=bind,src=$release_dir,dst=/upgrade" \
  --mount type=bind,src=/var/discourse/containers,dst=/containers \
  "$previous_image" -ryaml -rjson -rfileutils -rbase64 -rdigest -e '
  root = ARGV.fetch(0)
  manifest = JSON.parse(File.read("#{root}/manifest.json"))
  fresh = YAML.load_file("#{root}/app.yml")
  path = "/containers/app.yml"
  live = YAML.load_file(path)
  raise "Unexpected live host/version" unless live.dig("env", "DISCOURSE_HOSTNAME") == manifest.fetch("hostname") && live.dig("params", "version") == fresh.dig("params", "version")
  source = fresh.fetch("hooks").fetch("after_code").find { |hook| hook.dig("file", "path") == "/tmp/svdex-plugin.tar.gz.b64" }
  target = live.fetch("hooks").fetch("after_code").find { |hook| hook.dig("file", "path") == "/tmp/svdex-plugin.tar.gz.b64" }
  raise "Expected plugin payload" unless source && target
  target["file"]["contents"] = source.fetch("file").fetch("contents")
  File.write("#{path}.candidate", YAML.dump(live), perm: 0600)
  File.rename("#{path}.candidate", path)
  puts "Updated plugin payload; live environment preserved."
' /upgrade
phase=rebuild
write_state running
touch "$recovery_dir/rebuild-started"
cd /var/discourse
install -m 600 /dev/null /var/log/svdex-build.log
# A failed build can already have migrated the shared database. Keep the old
# image and state for a verified recovery; never start it blindly.
(umask 022; ./launcher rebuild app </dev/null) > /var/log/svdex-build.log 2>&1
curl -fsS --retry 30 --retry-all-errors --retry-delay 5 --max-time 10 "https://$hostname/srv/status" >/dev/null

phase=theme
write_state running
cp "$release_dir/appearance/common.scss" "$shared/appearance/common.scss"
cp -a "$release_dir/site-pages" "$shared/"
install -m 644 "$release_dir/apply-site-pages.rb" "$shared/apply-site-pages.rb"
install -m 644 "$release_dir/verify-production.rb" "$shared/verify-production.rb"
install -m 644 "$release_dir/import-public-catalog.rb" "$shared/import-public-catalog.rb"
bash "$release_dir/aws/replace-theme-sources.sh" "$release_dir" "$shared"
find "$shared" -type d -exec chmod 755 {} +
find "$shared" -type f ! -name app.yml -exec chmod 644 {} +
# Apply the paired DB-backed themes as one transaction.
docker exec -u discourse -e "SVDEX_RELEASE_HOST=$hostname" app bash -lc 'cd /var/www/discourse && bundle exec rails runner '\''
  raise "Unexpected release host" unless GlobalSetting.hostname == ENV.fetch("SVDEX_RELEASE_HOST")
  ActiveRecord::Base.transaction do
    parent = Theme.find(SiteSetting.default_theme_id)
    raise "Expected SVDEX theme" unless parent.name == "SVDEX"
    components = { "sidebar" => "SVDEX Sidebar", "interface" => "SVDEX Interface" }.map do |folder, name|
      id = Theme.find_by(name: name, component: true)&.id
      theme = RemoteTheme.import_theme_from_directory("/shared/svdex-release/#{folder}", theme_id: id)
      raise theme.errors.full_messages.join(", ") unless theme.persisted? && theme.errors.empty?
      raise "#{name} JavaScript compilation failed" if theme.javascript_cache&.content.to_s.start_with?("throw new Error(")
      failures = theme.theme_fields.filter_map { |field| field.error.presence }
      raise failures.join("\n") if failures.any?
      theme.id
    end
    parent.child_theme_ids = (parent.child_theme_ids + components).uniq
    parent.set_field(target: :common, name: "scss", value: File.read("/shared/svdex-release/appearance/common.scss"))
    parent.save!
    failures = parent.theme_fields.filter_map { |field| field.error.presence }
    raise failures.join("\n") if failures.any?
  end
  puts "Native theme updated."
'\'''

phase=verify
write_state running
if [[ "$hostname" == svdex.com ]]; then
  docker exec -u discourse -e SVDEX_PRODUCTION_CHECK=1 app bash -lc 'cd /var/www/discourse && bundle exec rails runner /shared/svdex-release/verify-production.rb'
else
  after=$(staging_snapshot)
  if [[ "$after" != "$before" ]]; then
    echo "Staging accounts, settings, permissions, or preserved records changed" >&2
    exit 1
  fi
fi
python3 - "$release_dir" <<'PYTHON'
import datetime, hashlib, json, pathlib, subprocess, sys
root = pathlib.Path(sys.argv[1])
manifest = json.loads((root / "manifest.json").read_text())
shared = pathlib.Path("/var/discourse/shared/standalone/svdex-release")
checked = 0
for name, expected in manifest["files"].items():
    if name.startswith("deploy/discourse/plugins/discourse-svdex/"):
        relative = name.removeprefix("deploy/discourse/plugins/discourse-svdex/")
        data = subprocess.check_output(["docker", "exec", "app", "cat", "/var/www/discourse/plugins/discourse-svdex/" + relative])
    elif name.startswith("frontend/discourse-sidebar/"):
        data = (shared / "sidebar" / name.removeprefix("frontend/discourse-sidebar/")).read_bytes()
    elif name.startswith("frontend/discourse-interface/"):
        data = (shared / "interface" / name.removeprefix("frontend/discourse-interface/")).read_bytes()
    elif name == "frontend/discourse-appearance/common.scss":
        data = (shared / "appearance/common.scss").read_bytes()
    elif name == "deploy/discourse/import-public-catalog.rb":
        data = (shared / "import-public-catalog.rb").read_bytes()
    else:
        continue
    assert hashlib.sha256(data).hexdigest() == expected, name
    checked += 1
record_path = pathlib.Path("/var/lib/svdex/deployment.json")
record = json.loads(record_path.read_text()) if record_path.exists() else {}
record.update(source_commit=manifest["source_commit"], source_tree=manifest["source_tree"], verified_source_files=checked,
    image_id=json.loads(subprocess.check_output(["docker", "inspect", "app"]))[0]["Image"],
    runtime_app_sha256=hashlib.sha256(pathlib.Path("/var/discourse/containers/app.yml").read_bytes()).hexdigest(),
    recorded_at=datetime.datetime.now(datetime.timezone.utc).isoformat())
temporary = record_path.with_suffix(".tmp")
temporary.write_text(json.dumps(record, indent=2) + "\n")
temporary.chmod(0o600)
published_manifest = shared / "manifest.json"
next_manifest = published_manifest.with_suffix(".candidate")
next_manifest.write_bytes((root / "manifest.json").read_bytes())
next_manifest.chmod(0o644)
next_manifest.replace(published_manifest)
temporary.replace(record_path)
print("Verified deployed source files:", checked)
PYTHON
phase=complete
write_state success
printf 'Upgraded release; rollback files: %s\n' "$recovery_dir"
