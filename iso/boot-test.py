#!/usr/bin/env python3
"""Start the ISO in a virtual machine, take pictures, and check what each boot mode does to a disk.
The first start sets a password in Clean mode; the second is in the mode being tested, and must ask for it.
usage: boot-test.py <iso> <clean|work|evidence> <bios|uefi> <output folder>"""
import hashlib, json, os, re, shutil, socket, subprocess, sys, time

iso, mode, firmware, out = sys.argv[1:5]
os.makedirs(out, exist_ok=True)
disk, sock, serial = "suspect.img", "monitor.sock", f"{out}/{mode}-serial.txt"
subprocess.run(["truncate", "-s", "64M", disk], check=True)
subprocess.run(["mkfs.ext4", "-q", "-F", "-L", "SUSPECT", disk], check=True)
sha = lambda: hashlib.sha256(open(disk, "rb").read()).hexdigest()
before = sha()
PASSWORD, stick = "boot test 1", "stick-1.qcow2"
room = os.path.getsize(iso) // 512 * 512 + 2**30
subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", "-b", os.path.abspath(iso), "-F", "raw", stick, str(room)], check=True)

cmd = ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "4", "-m", "8192", "-vga", "std", "-display", "none",
       "-monitor", f"unix:{sock},server,nowait", "-serial", f"file:{serial}", "-nic", "none", "-device", "qemu-xhci",
       "-drive", "if=none,id=iso,format=qcow2,file=STICK", "-device", "usb-storage,drive=iso,bootindex=1",
       "-device", "usb-tablet", "-drive", f"if=virtio,format=raw,file={disk}"]
if firmware == "uefi":
    shutil.copy("/usr/share/OVMF/OVMF_VARS_4M.fd", "vars.fd")
    cmd += ["-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd", "-drive", "if=pflash,format=raw,file=vars.fd"]
def start():
    global vm, mon
    if os.path.exists(sock): os.remove(sock)
    vm = subprocess.Popen([c.replace("STICK", stick) for c in cmd])
    time.sleep(2)
    mon = socket.socket(socket.AF_UNIX); mon.connect(sock)
def choose(mode, name):
    for i in range(6):  # catch the boot menu before its countdown ends
        time.sleep(1.5); shot(f"{name}{i:02}")
    for _ in range({"clean": 0, "work": 1, "evidence": 2}[mode]): key("down", 0.4)
    shot(f"{name}-chosen"); key("ret")
def tell(line, wait=0.05): mon.sendall(line.encode() + b"\n"); time.sleep(wait)
def key(k, wait=0.05): tell(f"sendkey {k}", wait)
def shot(name):
    tell(f"screendump {out}/{mode}-{name}.ppm", 2)
    subprocess.run(["convert", f"{out}/{mode}-{name}.ppm", f"{out}/{mode}-{name}.png"], check=True)
    os.remove(f"{out}/{mode}-{name}.ppm")
NAMED = {" ": "spc", "-": "minus", "/": "slash", ".": "dot", ";": "semicolon", "=": "equal", "\n": "ret", ",": "comma", "'": "apostrophe",
         "|": "shift-backslash", ">": "shift-dot", "&": "shift-7", "_": "shift-minus", '"': "shift-apostrophe", ":": "shift-semicolon", "$": "shift-4"}
def type_(text):
    for c in text: key(NAMED.get(c) or (f"shift-{c.lower()}" if c.isupper() else c), 0.06)

try:
    start(); choose("clean", "first"); time.sleep(75); shot("set-password")
    type_(PASSWORD + "\n"); time.sleep(2); type_(PASSWORD + "\n"); time.sleep(40); shot("password-set")
    vm.terminate(); vm.wait()
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", "-b", stick, "-F", "qcow2", "stick-2.qcow2"], check=True)
    stick = "stick-2.qcow2"
    start(); choose(mode, "menu"); time.sleep(75); shot("locked")
    if mode != "work": type_("not the password\n"); time.sleep(8); shot("wrong-password")
    type_(PASSWORD + "\n"); time.sleep(70); shot("desktop")
    key("ctrl-alt-t", 12)
    type_("clear; cat /proc/cmdline | sudo tee /dev/ttyS0; sudo lsblk -o NAME,SIZE,RO,LABEL,MOUNTPOINTS | sudo tee /dev/ttyS0\n"); time.sleep(5); shot("disks")
    type_("clear; sudo dd if=/dev/urandom of=/dev/vda bs=512 count=8 conv=fsync\n"); time.sleep(4); shot("write-attempt")
    type_("clear; cl-toolkit list | sudo tee /dev/ttyS0; cl-case\n"); time.sleep(4); shot("tools")
    type_("clear; vol -h | head -3 | sudo tee /dev/ttyS0; dpkg -l | grep -c ii | sudo tee /dev/ttyS0; echo CHECKS-DONE | sudo tee /dev/ttyS0\n"); time.sleep(15); shot("volatility")
    type_("exit\n"); time.sleep(2); key("alt-f1", 4); shot("applications")
finally:
    vm.terminate(); vm.wait()
after = sha()
text = open(serial, errors="replace").read()
print(text[-6000:])
print("disk unchanged" if before == after else "disk was written to")
changed = [m for m in json.loads(subprocess.run(["qemu-img", "map", "--output=json", stick], check=True, capture_output=True, text=True).stdout) if m["depth"] == 0]
if mode == "evidence" and changed: sys.exit("EVIDENCE MODE WROTE TO THE CLOISTER STICK")
if "CHECKS-DONE" not in text: sys.exit("Cloister did not reach a working terminal; see the pictures")
if mode == "evidence" and before != after: sys.exit("EVIDENCE MODE LET THE DISK BE WRITTEN TO")
if mode != "evidence" and before == after: sys.exit("the write test did nothing, so the evidence result would prove nothing")
