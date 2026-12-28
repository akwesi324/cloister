// Downloads every tool in manifest.json, checks its SHA-256 and packs them all into one zip:
//   node iso/toolkit/bundle.mjs   ->  iso/dist/cloister-toolkit.zip
// The ISO build installs that zip; on a running system: sudo cl-toolkit install cloister-toolkit.zip
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { download } from "../../launcher/images.js";

const here = path.dirname(fileURLToPath(import.meta.url));
const dist = path.join(here, "..", "dist");
const stage = path.join(dist, "stage");
const files = path.join(stage, "files");
const zip = path.join(dist, "cloister-toolkit.zip");
const { tools } = JSON.parse(fs.readFileSync(path.join(here, "manifest.json"), "utf8"));
const sha256 = (file) => crypto.createHash("sha256").update(fs.readFileSync(file)).digest("hex");

fs.mkdirSync(files, { recursive: true });
const wanted = new Set(tools.map((t) => t.url.split("/").pop()));
for (const f of fs.readdirSync(files)) if (!wanted.has(f.replace(/\.part$/, ""))) fs.rmSync(path.join(files, f));

const results = await Promise.allSettled(tools.map(async (t) => {
  const dest = path.join(files, t.url.split("/").pop());
  if (!fs.existsSync(dest)) await download(t.url, dest);
  const got = sha256(dest);
  if (got !== t.sha256) {
    fs.rmSync(dest);
    throw new Error(`${t.name}: SHA-256 is ${got}, expected ${t.sha256}. The file was deleted.`);
  }
  console.log(`ok   ${t.name} ${t.version}  ${(fs.statSync(dest).size / 2 ** 20).toFixed(1)} MB`);
}));
const failed = results.filter((r) => r.status === "rejected");
if (failed.length) {
  for (const f of failed) console.error(`FAIL ${f.reason.message}`);
  process.exit(1);
}

fs.copyFileSync(path.join(here, "manifest.json"), path.join(stage, "manifest.json"));
fs.copyFileSync(path.join(here, "..", "overlay", "includes.chroot", "usr", "local", "bin", "cl-toolkit"), path.join(stage, "cl-toolkit"));
const sums = ["manifest.json", "cl-toolkit", ...[...wanted].sort().map((f) => `files/${f}`)];
fs.writeFileSync(path.join(stage, "SHA256SUMS"), sums.map((f) => `${sha256(path.join(stage, f))}  ${f}\n`).join(""));

fs.rmSync(zip, { force: true });
const entries = ["SHA256SUMS", ...sums];
if (process.platform === "win32") {
  execFileSync(path.join(process.env.SystemRoot, "System32", "tar.exe"), ["-a", "-c", "-f", zip, ...entries], { cwd: stage });
} else execFileSync("zip", ["-q", "-X", zip, ...entries], { cwd: stage });
fs.writeFileSync(`${zip}.sha256`, `${sha256(zip)}  cloister-toolkit.zip\n`);
console.log(`\n${zip}\n${(fs.statSync(zip).size / 2 ** 20).toFixed(1)} MB, ${tools.length} tools`);
