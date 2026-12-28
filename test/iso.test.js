import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const iso = path.join(path.dirname(fileURLToPath(import.meta.url)), "..", "iso");
const overlay = path.join(iso, "overlay");
const bin = path.join(overlay, "includes.chroot", "usr", "local", "bin");
const read = (...p) => fs.readFileSync(path.join(...p), "utf8");
const hasBash = spawnSync("bash", ["-c", "command -v sha256sum && command -v awk"]).status === 0;

test("toolkit: every tool is https and pinned to a SHA-256", () => {
  const { tools } = JSON.parse(read(iso, "toolkit", "manifest.json"));
  assert.ok(tools.length >= 10);
  assert.equal(new Set(tools.map((t) => t.name)).size, tools.length);
  for (const t of tools) {
    assert.match(t.url, /^https:\/\/(github\.com|files\.pythonhosted\.org)\//, t.name);
    assert.match(t.sha256, /^[0-9a-f]{64}$/, t.name);
    assert.ok(["bin", "gz", "zip", "tar", "wheel"].includes(t.install), t.name);
  }
});

test("package lists: valid names, no duplicates", () => {
  const seen = new Set();
  for (const f of fs.readdirSync(path.join(overlay, "package-lists"))) {
    for (const line of read(overlay, "package-lists", f).split("\n").filter((l) => l && !l.startsWith("#"))) {
      assert.match(line, /^[a-z0-9][a-z0-9+.-]+$/, `${f}: ${line}`);
      assert.ok(!seen.has(line), `${line} is listed twice`);
      seen.add(line);
    }
  }
});

test("boot menus: evidence mode never opens saved storage", () => {
  for (const f of [["grub-pc", "grub.cfg"], ["syslinux_common", "live.cfg.in"]]) {
    const text = read(overlay, "bootloaders", ...f);
    const evidence = text.split("\n").filter((l) => /cloister_evidence/.test(l));
    assert.equal(evidence.length, 1);
    assert.match(evidence[0], /noswap.*noautomount/);
    assert.doesNotMatch(evidence[0], /persistence/);
    assert.equal(text.split("\n").filter((l) => /persistence-encryption=luks/.test(l)).length, 1);
  }
  assert.match(read(overlay, "includes.chroot", "etc", "udev", "rules.d", "00-cloister-evidence.rules"), /IMPORT\{cmdline\}="cloister_evidence".*--setro/);
});

test("shell scripts parse", { skip: !hasBash }, () => {
  for (const f of [path.join(iso, "build.sh"), path.join(overlay, "hooks", "live", "cloister.chroot"), path.join(bin, "cl-case"), path.join(bin, "cl-toolkit"), path.join(bin, "cloister-lock")]) {
    const r = spawnSync("bash", ["-n"], { input: fs.readFileSync(f) });
    assert.equal(r.status, 0, `${f}: ${r.stderr}`);
  }
});

test("cl-case: Evidence mode saves nothing until the case drive is open", { skip: !hasBash }, () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "cl-ready-")).replaceAll("\\", "/");
  try {
    fs.writeFileSync(`${tmp}/cmdline`, "boot=live noautomount cloister_evidence\n");
    const run = (cmdline) => spawnSync("bash", [path.join(bin, "cl-case").replaceAll("\\", "/"), "new", "op"], { encoding: "utf8", env: { ...process.env, CL_CASES: `${tmp}/cases`, CL_CMDLINE: cmdline } });
    const refused = run(`${tmp}/cmdline`);
    assert.notEqual(refused.status, 0);
    assert.match(refused.stderr, /Open it first/);
    assert.ok(!fs.existsSync(`${tmp}/cases`));
    assert.equal(run(`${tmp}/none`).status, 0);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test("start-up password: no desktop or text login starts without it", () => {
  const units = path.join(overlay, "includes.chroot", "etc", "systemd", "system");
  for (const u of ["getty@", "serial-getty@", "lightdm", "display-manager"]) {
    const text = read(units, `${u}.service.d`, "cloister-lock.conf");
    assert.match(text, /^Requires=cloister-lock\.service$/m, u);
    assert.match(text, /^After=cloister-lock\.service$/m, u);
  }
  assert.match(read(units, "cloister-lock.service"), /^ExecStart=\/usr\/local\/bin\/cloister-lock boot$/m);
  const src = read(bin, "cloister-lock");
  assert.equal(src.match(/--pbkdf argon2id/g).length, 2);
  assert.doesNotMatch(src, /cryptsetup[^\n]*\$(answer|new|old)\b(?!")/, "a password must never be an argument other programs can see");
});

test("cl-case: intake, verify, tampering, report", { skip: !hasBash }, () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "cl-case-")).replaceAll("\\", "/");
  const run = (...args) => spawnSync("bash", [path.join(bin, "cl-case").replaceAll("\\", "/"), ...args], { encoding: "utf8", env: { ...process.env, CL_CASES: `${tmp}/cases`, CL_EXAMINER: "tester" } });
  const dir = `${tmp}/cases/case-1`;
  try {
    assert.equal(run("new", "case-1").status, 0);
    assert.notEqual(run("new", "../escape").status, 0);
    assert.notEqual(run("new", "case-1").status, 0);
    fs.writeFileSync(`${tmp}/disk image.bin`, "evidence");
    const intake = run("intake", "case-1", `${tmp}/disk image.bin`, "seized\tlaptop");
    assert.equal(intake.status, 0, intake.stderr);
    const item = fs.readdirSync(`${dir}/evidence`)[0];
    assert.match(item, /-disk_image\.bin$/);
    assert.equal(run("log", "case-1", "moved to safe").status, 0);
    const ok = run("verify", "case-1");
    assert.equal(ok.status, 0, ok.stdout + ok.stderr);
    assert.match(ok.stdout, /The 1 item matches/);
    assert.equal(run("report", "case-1").status, 0);
    assert.match(read(dir, "report.md"), /disk_image\.bin \| `[0-9a-f]{64}` \|/);
    assert.notEqual(run("report", "case-1").status, 0, "must not overwrite a report");

    const log = read(dir, "custody.tsv");
    fs.writeFileSync(`${dir}/custody.tsv`, log.replace("moved to safe", "moved to desk"));
    const edited = run("verify", "case-1");
    assert.notEqual(edited.status, 0);
    assert.match(edited.stdout, /LOG CHANGED/);

    fs.writeFileSync(`${dir}/custody.tsv`, log);
    fs.chmodSync(`${dir}/evidence/${item}`, 0o644);
    fs.writeFileSync(`${dir}/evidence/${item}`, "evidenCe");
    const changed = run("verify", "case-1");
    assert.notEqual(changed.status, 0);
    assert.match(changed.stdout, /CHANGED {2}/);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test("cl-case: face/CDR work is locked until consent or a warrant is recorded", { skip: !hasBash }, () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "cl-auth-")).replaceAll("\\", "/");
  const run = (...args) => spawnSync("bash", [path.join(bin, "cl-case").replaceAll("\\", "/"), ...args], { encoding: "utf8", env: { ...process.env, CL_CASES: `${tmp}/cases`, CL_EXAMINER: "tester" } });
  try {
    assert.equal(run("new", "op").status, 0);
    assert.notEqual(run("authorized", "op").status, 0, "a fresh case must NOT be authorised");
    assert.notEqual(run("authorize", "op", "", "").status, 0, "authorise needs who + scope");
    assert.equal(run("authorize", "op", "J. Doe consent", "phone photos only").status, 0);
    assert.equal(run("authorized", "op").status, 0, "recorded authorisation must unlock the case");
    assert.match(read(`${tmp}/cases/op`, "authorization.tsv"), /J\. Doe consent\tphone photos only/);
    assert.match(read(`${tmp}/cases/op`, "custody.tsv"), /\tauthorized\t/);
  } finally {
    fs.rmSync(tmp, { recursive: true, force: true });
  }
});

test("cl-identity: enrolling someone else needs their consent stated", () => {
  const src = read(bin, "cl-identity");
  assert.match(src, /name != "me" and not args\.consent/);
});

test("guardrail tools carry no network or web-lookup capability", () => {
  for (const t of ["cl-identity", "cl-cdr"]) {
    const src = read(bin, t);
    assert.doesNotMatch(src, /\b(requests|urllib|urlopen|httpx|socket|http\.client|aiohttp)\b/, `${t} must not reach the network`);
    assert.doesNotMatch(src, /clearview|scrape|pimeyes/i, `${t} must not mention stranger-identification`);
  }
});
