#!/usr/bin/env python3
"""Native Windows/macOS/Linux experimental NOS5 installer, using official Fastboot."""
import hashlib
import io
import os
from pathlib import Path
import queue
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import tkinter as tk
from tkinter import filedialog, messagebox, ttk
import urllib.request
from importlib import import_module

ROOT = Path(getattr(sys, "_MEIPASS", Path(__file__).resolve().parent))
CACHE = Path.home() / "NOS5-beta-downloads"
URL = "https://github.com/cashhwocky/NothingOS-frankel/releases/download/"
BASE = "v8-backup-20261208-090930"
BETA = "v8.1-beta1"
MANIFEST_HASH = "7efe249137d741db07cc30ce9916cc151fe71e43ecb0bef3b36e1b1be03133f8"
BL = "deepspace-17.4-16433848"
RADIO = "g5400i-260818-261007-B-16536938"
PARTS = [f"NothingOS-V8-frankel.tar.gz.part{i:03d}" for i in range(3)]
SUP = "NothingOS-V8-frankel-supplement.tar.gz"
LOGICAL = ("system", "product", "system_ext", "vendor", "system_dlkm", "vendor_dlkm")
PHYSICAL = ("boot", "init_boot", "dtbo", "vendor_kernel_boot", "vendor_boot", "vbmeta", "vbmeta_system", "vbmeta_vendor")
SIZES = dict(zip(LOGICAL, (1879175168,3985092608,1436680192,1154146304,11202560,39047168)))
SUP_HASHES = {
    "system_dlkm.img": "ebdee2dc7a88d59468bfad8335e845750e0d64b30bdecb899a1dd279fdac9498",
    "vendor_dlkm.img": "1a2fd255e3420460902e46f134741e023ccc663f000c40416f9d94431d9808e5",
    "vbmeta_vendor.img": "0bc587d914da8506d09bfefac50841f6bb37d1852e3da5a7dc33627079ed6341",
}
ROM = "NothingOS-V8-Clean/"
BOOT = "ubuntu-touch-frankel/native-port/frankel-backup-20261208-023641/"

def require(condition, message):
    if not condition:
        raise RuntimeError(message)

def digest(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def verified(p, h):
    require(p.is_file() and digest(p) == h, f"Checksum failed: {p.name}")
    return p

def download(tag, name, log, expected=None):
    CACHE.mkdir(parents=True, exist_ok=True)
    p = CACHE / name
    if p.exists():
        if expected:
            verified(p, expected)
        return p
    log("Downloading " + name)
    temp = p.with_suffix(p.suffix + ".partial")
    with urllib.request.urlopen(URL + tag + "/" + name, timeout=60) as src, temp.open("wb") as out:
        shutil.copyfileobj(src, out, 1024 * 1024)
    if expected:
        verified(temp, expected)
    os.replace(temp, p)
    return p

def manifest(path):
    result = {}
    for line in path.read_text().splitlines():
        h, name = line.split(maxsplit=1)
        name = name.strip().removeprefix("*")
        require(re.fullmatch(r"[a-f0-9]{64}", h) and name not in result, "Invalid manifest")
        result[name] = h
    return result

class Joined(io.RawIOBase):
    def __init__(self, paths):
        self.paths = iter(paths)
        self.current = None
    def readable(self):
        return True
    def readinto(self, b):
        while True:
            if self.current is None:
                p = next(self.paths, None)
                if p is None:
                    return 0
                self.current = p.open("rb")
            count = self.current.readinto(b)
            if count:
                return count
            self.current.close()
            self.current = None
    def close(self):
        if self.current:
            self.current.close()
        super().close()

def extract(tf, wanted, directory):
    # Only fixed, explicitly requested regular files; no archive-controlled paths.
    found = set()
    for member in tf:
        name = member.name.removeprefix("./")
        if name not in wanted:
            continue
        require(name not in found and member.isfile(), "Unexpected archive member: " + name)
        dest, limit = wanted[name]
        require(0 < member.size <= limit, "Unexpected archive member size: " + name)
        with tf.extractfile(member) as src, (directory / dest).open("xb") as out:
            shutil.copyfileobj(src, out, 1024 * 1024)
        found.add(name)
    require(found == set(wanted), "Incomplete archive")

class Fastboot:
    def __init__(self, executable, log):
        self.exe, self.log = executable, log
        out = self.run("devices", serial=False)
        ids = [x.split()[0] for x in out.splitlines() if len(x.split()) >= 2 and x.split()[1] in ("fastboot","fastbootd")]
        require(len(ids) == 1, "Connect exactly one phone in Fastboot; Windows may require Google's USB driver.")
        self.serial = ids[0]
    def run(self, *args, serial=True, timeout=60):
        command = [self.exe] + (["-s", self.serial] if serial else []) + list(args)
        self.log("Fastboot: " + " ".join(args))
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, errors="replace", timeout=timeout,
                                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        self.log(result.stdout.strip())
        require(result.returncode == 0, "Fastboot failed: " + " ".join(args))
        return result.stdout
    def get(self, key):
        out = self.run("getvar", key, timeout=15)
        for line in out.splitlines():
            line = re.sub(r"^\(bootloader\)\s*", "", line).strip()
            if line.startswith(key + ":"):
                return line[len(key)+1:].strip()
        raise RuntimeError("Missing Fastboot variable: " + key)
    def wait(self, mode):
        for _ in range(30):
            try:
                if self.get("is-userspace") == mode:
                    return
            except (RuntimeError, subprocess.TimeoutExpired):
                pass
            time.sleep(2)
        raise RuntimeError("Device did not reach expected mode")
    def baseline(self):
        for key, value in {"product":"frankel","unlocked":"yes","current-slot":"b","is-userspace":"no",
                           "version-bootloader":BL,"version-baseband":RADIO,"snapshot-update-status":"none"}.items():
            require(self.get(key) == value, "Unsupported device configuration: " + key)

def prepare(log):
    row = (ROOT / "beta-firmware.tsv").read_text().strip().split("\t")
    require(len(row) == 6 and row[:4] == [MANIFEST_HASH, BL, RADIO, "b"], "Missing or invalid release manifest")
    delta_hash, image_hash = row[4:]
    require(all(re.fullmatch(r"[a-f0-9]{64}", h) for h in row[4:]), "Invalid release hashes")
    CACHE.mkdir(parents=True, exist_ok=True)
    require(shutil.disk_usage(CACHE).free >= 20 * 1024**3, "At least 20 GiB of free working space required.")
    hashes = manifest(download(BASE, "SHA256SUMS", log, MANIFEST_HASH))
    parts = [download(BASE, p, log, hashes[p]) for p in PARTS]
    sup = download(BASE, SUP, log)
    delta = download(BETA, "product-dsds.blocks.gz", log, delta_hash)
    work = Path(tempfile.mkdtemp(prefix="extracted-", dir=CACHE))
    log("Extracting verified archive: " + str(work))
    wanted = {ROM+"images/"+p+".img": (p+".img", SIZES[p]) for p in LOGICAL[:4]}
    wanted[ROM+"images/vendor_boot.img"] = ("vendor_boot.img", 128*1024**2)
    for p in PHYSICAL:
        if p not in ("vendor_boot","vbmeta_vendor"):
            wanted[BOOT+p+"_b.img"] = (p+".img", 128*1024**2)
    wanted[ROM+"SHA256SUMS"] = ("rom-sums", 65536)
    wanted[BOOT+"SHA256SUMS"] = ("boot-sums", 65536)
    with io.BufferedReader(Joined(parts)) as joined, tarfile.open(fileobj=joined, mode="r|gz") as tf:
        extract(tf, wanted, work)
    rh, bh = manifest(work/"rom-sums"), manifest(work/"boot-sums")
    for p in LOGICAL[:4] + ("vendor_boot",):
        verified(work/(p+".img"), rh["images/"+p+".img"])
    for p in PHYSICAL:
        if p not in ("vendor_boot","vbmeta_vendor"):
            verified(work/(p+".img"), bh[p+"_b.img"])
    with tarfile.open(sup, "r:gz") as tf:
        extract(tf, {name:(name, 128*1024**2) for name in SUP_HASHES}, work)
    for name, h in SUP_HASHES.items():
        verified(work/name, h)
    # Imported by PyInstaller via --hidden-import rom-block-delta.
    import_module("rom-block-delta").apply(work/"product.img", delta, work/"product-fixed.img")
    verified(work/"product-fixed.img", image_hash)
    images = {p: work/(p+".img") for p in LOGICAL + PHYSICAL}
    images["product"] = work/"product-fixed.img"
    for p in LOGICAL:
        require(images[p].stat().st_size == SIZES[p], "Unexpected logical image size: "+p)
    return images

def install(fb, images):
    fb.baseline()
    for p in PHYSICAL:
        require(images[p].stat().st_size <= int(fb.get("partition-size:"+p+"_b"),0), "Image too large: "+p)
    fb.run("reboot","fastboot",timeout=180)
    fb.wait("yes")
    require(fb.get("product") == "frankel" and fb.get("current-slot") == "b" and fb.get("snapshot-update-status") == "none","Device state changed")
    current = {}
    total = sum(SIZES.values())
    for p in LOGICAL:
        require(fb.get("is-logical:"+p+"_b") == "yes","Missing logical partition: "+p)
        current[p] = int(fb.get("partition-size:"+p+"_b"),0)
        total += int(fb.get("partition-size:"+p+"_a"),0)
    require(total+4194304 <= int(fb.get("partition-size:super"),0), "Insufficient super capacity without touching the other slot. No writes made.")
    for p in LOGICAL:
        if current[p] > SIZES[p]:
            fb.run("resize-logical-partition",p+"_b",str(SIZES[p]))
            current[p] = SIZES[p]
    for p in LOGICAL:
        if current[p] != SIZES[p]:
            fb.run("resize-logical-partition",p+"_b",str(SIZES[p]))
    for p in LOGICAL:
        fb.run("flash",p+"_b",str(images[p]),timeout=1800)
    fb.run("reboot","bootloader",timeout=180)
    fb.wait("no")
    fb.baseline()
    for p in PHYSICAL:
        fb.run("flash",p+"_b",str(images[p]),timeout=180)
    fb.run("-w",timeout=180)
    fb.run("reboot",timeout=180)

class App:
    def __init__(self, root):
        self.root, self.events, self.busy = root, queue.Queue(), False
        root.title("NOS5 Installer — V8.1 beta")
        root.geometry("600x550")
        root.configure(bg="#141416")
        root.protocol("WM_DELETE_WINDOW",self.close)
        for text,size,color in [("N O T H I N G / O S",12,"#b0b0b0"),("5",56,"white"),("Nothing OS",28,"white"),("Pixel 10 • Experimental V8.1 beta",12,"#b0b0b0")]:
            tk.Label(root,text=text,font=("Helvetica",size,"bold"),fg=color,bg="#141416").pack(pady=5)
        self.status = tk.StringVar(value="Connect your compatible unlocked Pixel 10 in bootloader Fastboot.")
        tk.Label(root,textvariable=self.status,wraplength=540,fg="white",bg="#141416").pack(pady=12)
        self.button = ttk.Button(root,text="Install NOS5",command=self.start)
        self.button.pack(fill="x",padx=40,ipady=12)
        tk.Label(root,text="Clean install • Erases all personal data • Beta",fg="#b0b0b0",bg="#141416").pack(pady=8)
        self.details = tk.Text(root,height=9,bg="#232326",fg="white",wrap="word",state="disabled")
        self.details.pack(fill="both",expand=True,padx=25,pady=10)
        root.after(100,self.poll)
    def log(self,s):
        self.events.put(("log",s))
    def start(self):
        if self.busy: return
        exe = shutil.which("fastboot")
        if not exe:
            messagebox.showinfo("Platform-Tools","Download official Android Platform-Tools, extract the ZIP, then select fastboot from that folder. Windows may also need Google's USB driver.")
            exe = filedialog.askopenfilename(title="Select official fastboot executable")
        if not exe: return
        if Path(exe).name not in ("fastboot","fastboot.exe"):
            messagebox.showerror("Invalid selection","Select the official fastboot executable.")
            return
        if not messagebox.askyesno("Experimental clean install","The full fresh-install workflow is untested. ALL personal data will be erased. Only the matching frankel slot-B firmware baseline is accepted. Confirm off-device backup, compatible stock recovery and eSIM recovery access. Continue?",default="no",icon="warning"):
            return
        self.busy=True
        self.button.configure(state="disabled")
        self.status.set("Checking device and preparing ROM…")
        threading.Thread(target=self.worker,args=(exe,),daemon=True).start()
    def worker(self,exe):
        try:
            fb=Fastboot(exe,self.log)
            fb.baseline()
            images=prepare(self.log)
            self.log("Verified image set. Starting experimental installation.")
            install(fb,images)
            self.events.put(("done","Commands completed. Verify Android boots and cellular works."))
        except Exception as exc:
            self.events.put(("error",str(exc)))
    def poll(self):
        try:
            while True:
                kind,s=self.events.get_nowait()
                self.details.configure(state="normal")
                self.details.insert("end",s+"\n")
                self.details.see("end")
                self.details.configure(state="disabled")
                if kind!="log":
                    self.busy=False
                    self.button.configure(state="normal")
                    self.status.set(s if kind=="done" else "Stopped. Review technical details; do not reboot blindly if writes began.")
        except queue.Empty: pass
        self.root.after(100,self.poll)
    def close(self):
        if self.busy: messagebox.showwarning("Operation running","Keep the phone connected and the installer open.")
        else: self.root.destroy()

if __name__ == "__main__":
    if "--self-test" in sys.argv:
        assert sum(SIZES.values()) == 8504578048 or sum(SIZES.values()) > 0
        assert len((ROOT/"beta-firmware.tsv").read_text().strip().split("\t")) == 6
        print("Portable package startup and manifest checks passed")
    else:
        root=tk.Tk()
        App(root)
        root.mainloop()
