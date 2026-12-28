#!/usr/bin/env python3
"""Start the ISO in a virtual machine, take pictures, and check what each boot mode does to a disk.
usage: boot-test.py <iso> <clean|work|evidence> <bios|uefi> <output folder>"""
import hashlib, os, re, shutil, socket, subprocess, sys, time

iso, mode, firmware, out = sys.argv[1:5]
os.makedirs(out, exist_ok=True)
disk, sock, serial = "suspect.img", "monitor.sock", f"{out}/{mode}-serial.txt"
subprocess.run(["truncate", "-s", "64M", disk], check=True)
subprocess.run(["mkfs.ext4", "-q", "-F", "-L", "SUSPECT", disk], check=True)
sha = lambda: hashlib.sha256(open(disk, "rb").read()).hexdigest()
before = sha()

cmd = ["qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "4", "-m", "8192", "-vga", "std", "-display", "none",
       "-monitor", f"unix:{sock},server,nowait", "-serial", f"file:{serial}", "-nic", "none", "-device", "qemu-xhci",
       "-drive", f"if=none,id=iso,format=raw,readonly=on,file={iso}", "-device", "usb-storage,drive=iso,bootindex=1",
       "-device", "usb-tablet", "-drive", f"if=virtio,format=raw,file={disk}"]
if firmware == "uefi":
    shutil.copy("/usr/share/OVMF/OVMF_VARS_4M.fd", "vars.fd")
    cmd += ["-drive", "if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd", "-drive", "if=pflash,format=raw,file=vars.fd"]
vm = subprocess.Popen(cmd)
time.sleep(2)
mon = socket.socket(socket.AF_UNIX); mon.connect(sock)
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
    for i in range(14):  # catch the boot menu before its countdown ends
        time.sleep(1.5); shot(f"menu{i:02}")
        if i == 5:
            for _ in range({"clean": 0, "work": 1, "evidence": 2}[mode]): key("down", 0.4)
            shot("chosen"); key("ret"); break
    time.sleep(100); shot("desktop")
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
if "CHECKS-DONE" not in text: sys.exit("Cloister did not reach a working terminal; see the pictures")
if mode == "evidence" and before != after: sys.exit("EVIDENCE MODE LET THE DISK BE WRITTEN TO")
if mode != "evidence" and before == after: sys.exit("the write test did nothing, so the evidence result would prove nothing")
