// Checks every name in the package lists against Kali's live index, so a renamed package
// fails in a minute instead of hours into an ISO build.
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const dir = path.join(path.dirname(fileURLToPath(import.meta.url)), "overlay", "package-lists");
const wanted = new Map();
for (const f of fs.readdirSync(dir)) {
  for (const line of fs.readFileSync(path.join(dir, f), "utf8").split("\n")) {
    const name = line.trim();
    if (name && !name.startsWith("#")) wanted.set(name, f);
  }
}
const mirror = process.env.BUILD_MIRROR || "http://http.kali.org/kali";
const known = new Set();
await Promise.all(["main", "contrib", "non-free", "non-free-firmware"].map(async (c) => {
  const res = await fetch(`${mirror}/dists/kali-rolling/${c}/binary-amd64/Packages.gz`);
  if (!res.ok) throw new Error(`${c}: HTTP ${res.status}`);
  const text = zlib.gunzipSync(Buffer.from(await res.arrayBuffer())).toString("utf8");
  for (const m of text.matchAll(/^Package: (.+)$/gm)) known.add(m[1].trim());
}));
const missing = [...wanted].filter(([name]) => !known.has(name));
for (const [name, file] of missing) console.error(`NOT IN KALI  ${name}  (${file})`);
console.log(`${wanted.size - missing.length}/${wanted.size} packages found`);
process.exitCode = missing.length ? 1 : 0;
