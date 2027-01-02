// The rules that decide what may pass between compartments, run through the real `cl` with a
// stand-in for Incus. With no terminal and no zenity, every question is answered "no".
import { test } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawnSync } from "node:child_process";

const bash = spawnSync("bash", ["-c", "echo ${BASH_VERSINFO[0]}"], { encoding: "utf8" });
const skip = process.platform === "win32" || !(Number(bash.stdout) >= 4) ? "needs Linux and bash 4" : false;
const cl = path.resolve("guest/cloister/bin/cl");

function run(args, { rules, yes = false } = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "cl-"));
  const log = path.join(dir, "log");
  fs.writeFileSync(log, "");
  const stub = (name, body) => fs.writeFileSync(path.join(dir, name), `#!/bin/bash\n${body}\n`, { mode: 0o755 });
  stub("incus", `echo "$*" >> "${log}"\n[ "$1" = list ] && echo RUNNING\n[ "$1 $2" = "exec soc" ] && echo secret\nexit 0`);
  stub("zenity", `echo "ASK $*" >> "${log}"\nexit ${yes ? 0 : 1}`);
  const file = path.join(dir, "rules");
  if (rules !== null) fs.writeFileSync(file, rules ?? fs.readFileSync("guest/cloister/rules.default", "utf8"));
  const r = spawnSync("bash", [cl, ...args], { encoding: "utf8", input: "", env: { ...process.env, PATH: `${dir}:${process.env.PATH}`, CL_RULES: file } });
  const calls = fs.readFileSync(log, "utf8");
  fs.rmSync(dir, { recursive: true });
  return { ...r, calls, asked: (calls.match(/^ASK/gm) || []).length, moved: /file push|xclip -selection clipboard -i/.test(calls) };
}

test("by default every copy asks, and no means no", { skip }, () => {
  for (const args of [["copy", "soc:a", "pentest"], ["clip", "soc", "pentest"]]) {
    const no = run(args);
    assert.equal(no.status, 1); assert.equal(no.asked, 1); assert.equal(no.moved, false);
    const yes = run(args, { yes: true });
    assert.equal(yes.asked, 1); assert.equal(yes.moved, true, yes.stderr);
  }
});

test("a throwaway compartment may never write to the vault", { skip }, () => {
  for (const args of [["copy", "dispo-ab12cd:a", "vault"], ["clip", "dispo-ab12cd", "vault"]]) {
    const r = run(args, { yes: true });
    assert.equal(r.status, 1); assert.match(r.stderr, /rules do not let/); assert.equal(r.asked, 0); assert.equal(r.moved, false);
  }
});

test("a rule can allow without asking, and the first match decides", { skip }, () => {
  const r = run(["copy", "soc:a", "forensics"], { rules: "copy soc forensics allow\n* * * deny\n" });
  assert.equal(r.status, 0, r.stderr); assert.equal(r.asked, 0); assert.equal(r.moved, true);
  assert.equal(run(["copy", "soc:a", "pentest"], { rules: "copy soc forensics allow\n* * * deny\n", yes: true }).status, 1);
});

test("nothing leaves the vault without questions, whatever the rules say", { skip }, () => {
  const rules = "* * * allow\n";
  assert.equal(run(["copy", "vault:a", "soc"], { rules, yes: true }).asked, 2);
  assert.equal(run(["clip", "vault", "soc"], { rules, yes: true }).asked, 1);
  assert.equal(run(["copy", "vault:a", "soc"], { rules }).moved, false);
});

test("missing or broken rules fall back to asking", { skip }, () => {
  assert.equal(run(["copy", "soc:a", "pentest"], { rules: null }).asked, 1);
  const r = run(["copy", "soc:a", "pentest"], { rules: "copy * * alow\n" });
  assert.equal(r.asked, 1); assert.match(r.stderr, /not understood/);
});

test("Tor Browser and Helium are kept on the right networks", { skip }, () => {
  assert.match(run(["dispose", "--net", "direct", "tor-browser"]).stderr, /needs the Tor network/);
  assert.match(run(["dispose"]).stderr, /not installed yet/);
  assert.match(run(["helium", "vault"]).stderr, /never gets a network/);
});
