import test from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, chmodSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { spawnSync } from "node:child_process";

const yaml = path => {
  const result = spawnSync("ruby", ["-ryaml", "-rjson", "-e", "puts JSON.generate(YAML.load_file(ARGV[0]))", path], { encoding: "utf8" });
  assert.equal(result.status, 0, result.stderr);
  return JSON.parse(result.stdout);
};

test("code-only upgrades contain no installation credentials or environment resets", () => {
  const temp = mkdtempSync(join(tmpdir(), "svdex-upgrade-"));
  try {
    const output = join(temp, "release");
    const result = spawnSync("ruby", ["scripts/prepare-discourse-production.rb", "--upgrade", output], { encoding: "utf8" });
    assert.equal(result.status, 0, result.stderr);
    const app = yaml(join(output, "app.yml"));
    assert.deepEqual(Object.keys(app).sort(), ["hooks", "params"]);
    assert.match(app.params.version, /^[0-9a-f]{40}$/);
    assert.ok(app.hooks.after_code[0].file.contents.length > 0);
    assert.equal(JSON.parse(readFileSync(join(output, "manifest.json"))).release_kind, "upgrade");
    const configure = readFileSync(join(output, "configure-upgrade-production.rb"), "utf8");
    const installer = readFileSync(join(output, "aws/upgrade-release.sh"), "utf8");
    for (const [, helper] of configure.matchAll(/require_relative "(configure-[a-z-]+)"/g)) {
      assert.ok(readFileSync(join(output, `${helper}.rb`), "utf8").length, `Missing packaged configuration dependency ${helper}`);
      assert.ok(!installer.includes(`${helper}.rb`), `Routine upgrade still invokes setup dependency ${helper}`);
    }
    assert.doesNotMatch(installer, /bundle exec rails runner .*configure-(?:upgrade-production|marketplace)|bundle exec rails runner .*retire-information-pages/);
    assert.ok(installer.indexOf("SVDEX_PRODUCTION_CHECK=1") < installer.indexOf("temporary.replace(record_path)"));
    assert.doesNotMatch(JSON.stringify(app), /SMTP|PASSWORD|LOGIN_REQUIRED|ALLOW_NEW_REGISTRATIONS|DEVELOPER_EMAIL/);
  } finally { rmSync(temp, { recursive: true, force: true }); }
});

test("GitHub role can only publish encrypted code, read receipts and invoke the exact deployment document/host", () => {
  const template = yaml("deploy/discourse/aws/github-delivery.yml");
  const role = template.Resources.DeployRole.Properties;
  const trust = role.AssumeRolePolicyDocument.Statement[0];
  assert.equal(trust.Action, "sts:AssumeRoleWithWebIdentity");
  assert.equal(trust.Condition.StringEquals["token.actions.githubusercontent.com:aud"], "sts.amazonaws.com");
  assert.equal(trust.Condition.StringEquals["token.actions.githubusercontent.com:sub"], "repo:${GitHubOwner}@${GitHubOwnerId}/${GitHubRepository}@${GitHubRepositoryId}:environment:production");
  const statements = role.Policies[0].PolicyDocument.Statement;
  assert.deepEqual(statements.map(s => s.Action).sort(), ["s3:GetObject", "s3:PutObject", "ssm:SendCommand"]);
  const put = statements.find(s => s.Action === "s3:PutObject");
  assert.ok(put.Resource.endsWith("/releases/github/*/release.tar.gz"));
  assert.equal(put.Condition.StringEquals["s3:x-amz-server-side-encryption"], "AES256");
  assert.ok(statements.find(s => s.Action === "s3:GetObject").Resource.endsWith("/deployments/github/*.json"));
  const command = statements.find(s => s.Action === "ssm:SendCommand");
  assert.equal(command.Resource.length, 2);
  assert.ok(command.Resource.every(r => !r.includes("*")));
  assert.ok(command.Resource.some(r => r.endsWith("document/${DeployDocument}")));
  assert.ok(command.Resource.some(r => r.endsWith("instance/${InstanceId}")));
});

test("host entry point rejects command injection before accessing host configuration", () => {
  for (const args of [["bad", "b".repeat(64), "123-1"], ["a".repeat(40), "b".repeat(64), "123-1;id"], ["a".repeat(40), "bad", "123-1"]]) {
    const result = spawnSync("bash", ["deploy/discourse/aws/deploy-approved-release.sh", ...args], { encoding: "utf8" });
    assert.equal(result.status, 2, result.stderr);
    assert.doesNotMatch(result.stderr, /svdex-aws.env/);
  }
});

test("delivery waits for a matching host receipt, surfaces failure and never reads SSM output", () => {
  const temp = mkdtempSync(join(tmpdir(), "svdex-delivery-"));
  try {
    mkdirSync(join(temp, "bin")); mkdirSync(join(temp, "artifacts"));
    writeFileSync(join(temp, "artifacts/release.tar.gz"), "checked release bytes");
    const aws = join(temp, "bin/aws");
    writeFileSync(aws, `#!/usr/bin/env python3
import sys,os,json
from pathlib import Path
args=sys.argv[1:]
with open(os.environ['AWS_CALL_LOG'],'a') as log: log.write(json.dumps(args)+'\\n')
if args[:2]==['ssm','send-command']:
    assert args[args.index('--document-name')+1]=='SVDEX-DeployReviewedRelease'
elif args[:2]==['s3','cp'] and args[2].startswith('s3://'):
    Path(args[3]).write_text(json.dumps({'source_commit':os.environ.get('SVDEX_RELEASE_SHA') or os.environ['GITHUB_SHA'],'run_id':'123-1','status':os.environ['RECEIPT_STATUS'],'phase':'verify'}))
elif args[:2]==['s3','cp']:
    assert args[args.index('--sse')+1]=='AES256'
else: raise RuntimeError('Unexpected permission needed')
`);
    chmodSync(aws, 0o755);
    for (const [status, releaseSha] of [["success", ""], ["failed", ""], ["success", "b".repeat(40)]]) {
      const log = join(temp, `calls-${status}-${releaseSha}`);
      const result = spawnSync("python3", [resolve("scripts/deploy-from-github.py")], { cwd: temp, encoding: "utf8", env: { ...process.env,
        PATH: `${join(temp, "bin")}:${process.env.PATH}`, AWS_CALL_LOG: log, RECEIPT_STATUS: status,
        GITHUB_SHA: "a".repeat(40), SVDEX_RELEASE_SHA: releaseSha, GITHUB_RUN_ID: "123", GITHUB_RUN_ATTEMPT: "1",
        SVDEX_ARTIFACT_BUCKET: "svdex-discourse-123456789012-us-east-1", SVDEX_INSTANCE_ID: "i-123abc" } });
      assert.equal(result.status === 0, status === "success", result.stderr);
      const calls = readFileSync(log, "utf8").trim().split("\n").map(JSON.parse);
      assert.equal(calls.length, 3);
      assert.equal(JSON.parse(calls[1][calls[1].indexOf("--parameters") + 1]).ReleaseSha[0], releaseSha || "a".repeat(40));
      assert.ok(!JSON.stringify(calls).includes("get-command-invocation"));
    }
  } finally { rmSync(temp, { recursive: true, force: true }); }
});

test("a partial upgrade keeps the last verified revision and records the failed phase", () => {
  const temp = mkdtempSync(join(tmpdir(), "svdex-upgrade-phases-"));
  try {
    const host = join(temp, "host");
    const forum = join(temp, "forum");
    const bin = join(temp, "bin");
    const shared = join(forum, "shared/standalone/svdex-release");
    const app = join(forum, "containers/app.yml");
    const record = join(host, "deployment.json");
    const release = join(temp, "release");
    for (const directory of [host, bin, join(forum, "containers"), join(shared, "appearance"), join(release, "aws"), join(release, "site-pages"), join(release, "appearance")]) {
      mkdirSync(directory, { recursive: true });
    }

    const previous = "a".repeat(40);
    const candidate = "b".repeat(40);
    const manifest = { hostname: "svdex.com", release_kind: "upgrade", source_dirty: false, source_commit: candidate, source_tree: "c".repeat(40), files: {} };
    writeFileSync(join(host, "site-ready"), "");
    writeFileSync(join(release, "manifest.json"), JSON.stringify(manifest));
    writeFileSync(join(release, "appearance/common.scss"), "body {}");
    for (const file of ["app.yml", "svdex-sidebar.tar.gz", "svdex-interface.tar.gz", "verify-production.rb", "import-public-catalog.rb", "apply-site-pages.rb"]) {
      writeFileSync(join(release, file), "stub");
    }
    const stub = (path, body) => writeFileSync(path, "#!/bin/bash\n" + body + "\n", { mode: 0o700 });
    stub(join(release, "aws/replace-theme-sources.sh"), "exit 0");
    stub(join(bin, "flock"), "exit 0");
    stub(join(bin, "curl"), "exit 0");
    stub(join(bin, "aws"), 'cp "$SVDEX_TEST_ARCHIVE" "$4"');
    stub(join(forum, "launcher"), `
if [[ "$SVDEX_TEST_FAILURE" == mutate ]]; then printf '%s\\n' "$SVDEX_TEST_CHANGED_DATA" > "$SVDEX_TEST_DATA"; fi
[[ "$SVDEX_TEST_FAILURE" != rebuild ]]
`);
    stub(join(bin, "docker"), `
case "$1" in
  run) printf 'candidate' > "$SVDEX_TEST_APP"; [[ "$SVDEX_TEST_FAILURE" != patch ]];;
  inspect) printf '[{"Image":"sha256:test"}]' ;;
  cp) exit 0;;
  exec)
    if [[ "$2" == app ]]; then
      case "$4" in
        DISCOURSE_HOSTNAME) if [[ -n "$SVDEX_TEST_HOST" ]]; then printf '%s' "$SVDEX_TEST_HOST"; else printf 'svdex.com'; fi;;
        DISCOURSE_DISABLE_EMAILS) printf yes;;
        DISCOURSE_LOGIN_REQUIRED) printf true;;
        DISCOURSE_ALLOW_NEW_REGISTRATIONS) printf false;;
      esac
    elif [[ "$*" == *SVDEX_STAGING_UPGRADE_DATA* ]]; then printf 'SVDEX_STAGE_SNAPSHOT '; cat "$SVDEX_TEST_DATA"
    elif [[ "$*" == *SVDEX_PRODUCTION_CHECK* ]]; then [[ "$SVDEX_TEST_FAILURE" != verify ]]
    else [[ "$SVDEX_TEST_FAILURE" != theme ]]; fi;;
  *) exit 2;;
esac
`);
    const archive = join(temp, "candidate.tar.gz");
    assert.equal(spawnSync("tar", ["-czf", archive, "-C", release, "."]).status, 0);
    const original = readFileSync("deploy/discourse/aws/upgrade-release.sh", "utf8");
    const script = join(temp, "upgrade.sh");
    writeFileSync(script, original.replaceAll("/var/lib/svdex", host)
      .replaceAll("/var/discourse", forum).replaceAll("/var/log/svdex-build.log", join(temp, "build.log"))
      .replaceAll("/run/svdex-upgrade.lock", join(temp, "upgrade.lock")));

    writeFileSync(app, "baseline");
    const activeManifest = join(shared, "manifest.json");
    for (const file of [record, activeManifest]) writeFileSync(file, JSON.stringify({ source_commit: previous }));
    let recoveryDirectory;
    for (const phase of ["patch", "rebuild", "theme", "verify", "complete"]) {
      const succeeded = phase === "complete";
      const result = spawnSync("bash", [script, "s3://svdex-discourse-test/releases/test/release.tar.gz"], {
        encoding: "utf8",
        env: {
          ...process.env, PATH: bin + ":" + process.env.PATH, SVDEX_TEST_ARCHIVE: archive,
          SVDEX_TEST_APP: app, SVDEX_TEST_FAILURE: succeeded ? "" : phase,
        },
      });
      assert.equal(result.status, succeeded ? 0 : 1, result.stderr);
      const state = JSON.parse(readFileSync(join(host, "upgrade-state.json"), "utf8"));
      assert.equal(state.phase, phase);
      assert.equal(state.status, succeeded ? "success" : "failed");
      recoveryDirectory ??= state.recovery_directory;
      assert.equal(state.recovery_directory, recoveryDirectory);
      assert.equal(readFileSync(join(recoveryDirectory, "previous-app.yml"), "utf8"), "baseline");
      for (const file of [record, activeManifest]) {
        assert.equal(JSON.parse(readFileSync(file, "utf8")).source_commit, succeeded ? candidate : previous);
      }
      assert.equal(readFileSync(app, "utf8"), phase === "patch" ? "baseline" : "candidate");
    }
    assert.equal(readFileSync(join(shared, "import-public-catalog.rb"), "utf8"), "stub");

    rmSync(join(host, "site-ready"));
    writeFileSync(join(host, "staging-host"), "");
    writeFileSync(join(release, "staging-upgrade-data.rb"), "stub");
    writeFileSync(join(release, "manifest.json"), JSON.stringify({
      ...manifest, hostname: "staging.svdex.com", release_kind: "staging", source_commit: "d".repeat(40),
    }));
    const snapshot = join(host, "staging-data");
    const baseline = "1".repeat(64);
    writeFileSync(snapshot, baseline + "\n");
    const runStaging = failure => spawnSync("bash", [script, "--staging", release], {
      encoding: "utf8",
      env: {
        ...process.env, PATH: bin + ":" + process.env.PATH, SVDEX_TEST_APP: app,
        SVDEX_TEST_HOST: "staging.svdex.com", SVDEX_TEST_FAILURE: failure,
        SVDEX_TEST_DATA: snapshot, SVDEX_TEST_CHANGED_DATA: "2".repeat(64),
      },
    });
    const changed = runStaging("mutate");
    assert.equal(changed.status, 1, changed.stderr);
    assert.match(changed.stderr, /preserved records changed/);
    const stagingManifest = readFileSync(join(release, "manifest.json"), "utf8");
    const failedState = readFileSync(join(host, "upgrade-state.json"), "utf8");
    writeFileSync(join(release, "manifest.json"), JSON.stringify({
      ...JSON.parse(stagingManifest), source_commit: "e".repeat(40),
    }));
    const different = runStaging("");
    assert.equal(different.status, 1, different.stderr);
    assert.match(different.stderr, /unfinished SVDEX upgrade/);
    assert.equal(readFileSync(join(host, "upgrade-state.json"), "utf8"), failedState);
    writeFileSync(join(release, "manifest.json"), stagingManifest);
    const retried = runStaging("");
    assert.equal(retried.status, 1, retried.stderr);
    assert.match(retried.stderr, /preserved records changed/);
    writeFileSync(snapshot, baseline + "\n");
    const recovered = runStaging("");
    assert.equal(recovered.status, 0, recovered.stderr);
  } finally { rmSync(temp, { recursive: true, force: true }); }
});
