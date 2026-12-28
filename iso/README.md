# Cloister ISO (personal CHFI / SOC / CEH edition)

A bootable, encrypted USB build of Cloister for one person's own use, built from Kali's
official live-build scripts plus this overlay. Unlike the VM edition, it runs on bare metal,
so the whole machine's RAM is available and no host OS sits underneath.

## Status
**Built, and started in virtual machines only** (28 December 2026, BIOS and UEFI, all three modes).
In Evidence mode a write to a virtual disk was refused. The start-up password was added after that build
and has only been tested in a small virtual machine, not in a full Cloister image. Not tested yet: a real laptop, real disks and
USB drives, saved storage in Work mode, the vault and face matching. Do not use it on real
evidence until those have been checked. A face match is a lead for a person to check, never proof.

## Boot modes
- **Clean** — nothing is kept after shutdown.
- **Work** — your files and settings on a LUKS-encrypted persistence partition.
- **Evidence** — Kali forensics mode (no swap, no auto-mount) *plus* a udev rule that forces
  every disk read-only. `cl-case drive` re-opens only a partition you label `CASES…`,
  and `cl-case` will not start or change a case until it is open, because nothing else would be kept.

## Start-up password
The first time you start Cloister from the USB stick, choose **Clean** and it asks you to set a password.
After that it asks at every start, in every mode, before the desktop or any login appears.
- It is a LUKS2 (Argon2id) password on a new partition in the stick's empty space, the one Work mode
  keeps your files on. The password itself is never stored. **If you forget it, those files are lost.**
- After three wrong tries there is a wait, up to 30 seconds. Type `erase` to wipe the stick's storage and start again.
- `sudo cloister-lock change` changes it. Evidence mode only checks it and never writes to the stick.
- If you already made encrypted storage on the stick, that password is the one it asks for.

What it protects: your Work files are unreadable without it. The rest of Cloister is the same public
software on every stick, so someone who can alter the stick or its boot menu can get past the question,
but not into your files. A DVD, or a stick with no empty space, cannot keep a password; Cloister says so.

## Build it (on GitHub Actions, or any Debian/Kali host with Docker)
```
node iso/toolkit/bundle.mjs      # download + verify the tools Kali doesn't package -> iso/dist/
sudo bash iso/build.sh           # or run the "Build ISO" workflow in the Actions tab
```
`iso/check-packages.mjs` validates every package name against Kali's live index first, so a
rename fails in a minute instead of hours in.

## Tools
- Kali's standard kit (`kali-linux-default`: Metasploit, Burp, nmap, John, sqlmap, …).
- CHFI: Sleuth Kit/Autopsy, Volatility 3, Plaso, dc3dd/Guymager, libyal parsers, RegRipper,
  Hayabusa, Velociraptor, MemProcFS, ALEAPP/iLEAPP, Hindsight, oletools, YARA, Ghidra.
- SOC: Suricata, Chainsaw, Sigma, tshark. (Zeek is left out: Kali's package can't be installed on current Kali.)
- CEH: `kali-linux-labs` (DVWA, Juice Shop — legal practice targets), plus recon/web tooling.
- Tools Kali does not package are pinned by version and SHA-256 in `toolkit/manifest.json`,
  bundled into one verified zip, and installed by `cl-toolkit`.

## Your own tools
- `cl-identity vault-init` / `unlock` — your face selects your encrypted document vault; your
  age passphrase is still what decrypts it (a face can be spoofed by a photo, so it is not the key).
- `cl-case` — case folders, hashed evidence intake, a tamper-evident chain-of-custody log, and reports.

## Consent and authorisation guardrails
`cl-identity compare` (case-scoped face matching) and `cl-cdr` (call-record / cell-site analysis)
only run on a case that carries a recorded authorisation:
```
cl-case authorize <case> "<who consented, or the warrant>" "<scope>"
```
By design these tools have **no** network code, no outside face or phone database, and no
number-lookup service. They can only ever see faces you enrol with consent or data already
inside a case folder. There is deliberately no stranger-identification capability (no Clearview-
style web matching, no live phone tracking) — that is designed out, not switched off.
