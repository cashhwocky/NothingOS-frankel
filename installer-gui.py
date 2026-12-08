#!/usr/bin/env python3
"""Nothing OS Installer: Ubuntu desktop front end for the guarded V8 backend."""
import os
import pathlib
import queue
import subprocess
import threading
import tkinter as tk
from tkinter import ttk, messagebox, filedialog

HERE = pathlib.Path(__file__).resolve().parent
BACKEND = HERE / "auto-flash.sh"
BG, PANEL, FG, MUTED, RED = "#101114", "#1c1e23", "#f4f4f5", "#a0a3aa", "#ef4444"

class Installer:
    def __init__(self, root):
        self.root = root
        self.root.title("Nothing OS Installer • frankel")
        self.root.geometry("850x700")
        self.root.minsize(660, 590)
        self.root.configure(bg=BG)
        self.events = queue.Queue()
        self.busy = False
        self.preflight_ok = False
        self.folder = tk.StringVar(value=str(pathlib.Path.home() / "nothingos-v8-release"))
        self.status = tk.StringVar(value="Ready to verify")
        self.root.protocol("WM_DELETE_WINDOW", self.close)
        style = ttk.Style(root)
        style.theme_use("clam")
        style.configure("Installer.TButton", background=PANEL, foreground=FG, padding=(12, 9), borderwidth=0)
        style.map("Installer.TButton", background=[("active", "#34363d")], foreground=[("disabled", "#777980")])
        style.configure("Accent.TButton", background=FG, foreground=BG, padding=(12, 9), borderwidth=0)
        style.map("Accent.TButton", background=[("active", "#dddddf"), ("disabled", "#33353a")], foreground=[("disabled", "#92949a")])
        style.configure("Installer.Horizontal.TProgressbar", troughcolor=PANEL, background=FG, borderwidth=0)
        main = tk.Frame(root, bg=BG, padx=28, pady=24)
        main.pack(fill="both", expand=True)
        tk.Label(main, text="N O T H I N G  /  I N S T A L L E R", bg=BG, fg=MUTED, font=("Monospace", 10)).pack(anchor="w")
        tk.Label(main, text="Pixel 10", bg=BG, fg=FG, font=("Sans", 32, "bold")).pack(anchor="w", pady=(8,0))
        tk.Label(main, text="frankel   /   Android 17   /   V8 experimental", bg=BG, fg=MUTED, font=("Monospace", 11)).pack(anchor="w", pady=(0,18))
        gate = (HERE / "validated-firmware.tsv").is_file()
        self.gated = not gate
        self.note = tk.Label(main, text="Experimental archive • Flashing locked until firmware qualification." if self.gated else "Clean install only • All personal data will be erased.", bg=PANEL, fg=FG, padx=14, pady=12, anchor="w", justify="left", wraplength=560)
        self.note.pack(fill="x", pady=(0,14))
        tk.Label(main, text="01  /  ROM DOWNLOAD DIRECTORY", bg=BG, fg=MUTED, font=("Monospace",10)).pack(anchor="w")
        row = tk.Frame(main, bg=BG)
        row.pack(fill="x", pady=(7,14))
        self.entry = tk.Entry(row, textvariable=self.folder, bg=PANEL, fg=FG, insertbackground=FG, relief="flat", font=("Monospace",10))
        self.entry.pack(side="left", fill="x", expand=True, ipady=9)
        self.browse = ttk.Button(row, text="Browse", style="Installer.TButton", command=self.choose)
        self.browse.pack(side="left", padx=(8,0))
        tk.Label(main, text="02  /  DEVICE & INSTALLATION", bg=BG, fg=MUTED, font=("Monospace",10)).pack(anchor="w")
        tk.Label(main, text="Connect one unlocked frankel in bootloader Fastboot mode.", bg=BG, fg=FG, anchor="w", justify="left", wraplength=560).pack(fill="x", pady=(6,10))
        row = tk.Frame(main, bg=BG)
        row.pack(fill="x")
        self.check = ttk.Button(row, text="Download & verify", style="Accent.TButton", command=lambda: self.run("--check"))
        self.check.pack(side="left", padx=(0,8))
        self.flash = ttk.Button(row, text="Clean install", style="Installer.TButton", command=self.confirm)
        self.flash.pack(side="left", padx=(0,8))
        self.post = ttk.Button(row, text="Cellular / DSDS", style="Installer.TButton", command=lambda: self.run("--postboot"))
        self.post.pack(side="left")
        tk.Label(main, textvariable=self.status, bg=BG, fg=FG, anchor="w", font=("Sans",11)).pack(fill="x", pady=(18,6))
        self.bar = ttk.Progressbar(main, mode="indeterminate", style="Installer.Horizontal.TProgressbar")
        self.bar.pack(fill="x")
        tk.Label(main, text="03  /  INSTALLATION LOG", bg=BG, fg=MUTED, font=("Monospace",10)).pack(anchor="w", pady=(14,6))
        logs = tk.Frame(main,bg=PANEL)
        logs.pack(fill="both", expand=True)
        self.log = tk.Text(logs, bg=PANEL, fg=FG, font=("Monospace",10), relief="flat", wrap="word", padx=12, pady=10, state="disabled")
        scroll = ttk.Scrollbar(logs, orient="vertical", command=self.log.yview)
        self.log.configure(yscrollcommand=scroll.set)
        scroll.pack(side="right", fill="y")
        self.log.pack(side="left", fill="both", expand=True)
        self.folder.trace_add("write", self.invalidate)
        self.write("Welcome. Use Download & verify to prepare the ROM.\nCellular / DSDS is for a booted phone with authorized USB debugging.\n")
        self.buttons()
        root.after(80,self.poll)

    def invalidate(self, *_):
        self.preflight_ok = False
        self.buttons()

    def choose(self):
        folder = filedialog.askdirectory(initialdir=str(pathlib.Path.home()))
        if folder:
            self.folder.set(folder)

    def write(self, line):
        self.log.configure(state="normal")
        self.log.insert("end",line)
        self.log.see("end")
        self.log.configure(state="disabled")

    def buttons(self):
        normal = "disabled" if self.busy else "normal"
        for widget in (self.check,self.post,self.browse,self.entry):
            widget.configure(state=normal)
        self.flash.configure(state="normal" if not self.busy and not self.gated and self.preflight_ok else "disabled")

    def confirm(self):
        if self.gated or not self.preflight_ok or self.busy:
            return
        if messagebox.askyesno("Erase phone?", "This is a CLEAN INSTALL. All personal data will be erased. Confirm backups, eSIM reactivation access and a compatible recovery path. Proceed?", icon="warning", default="no"):
            self.run("--flash")

    def run(self, mode):
        if self.busy or (mode == "--flash" and (self.gated or not self.preflight_ok)):
            return
        if not BACKEND.is_file():
            messagebox.showerror("Missing files","The installer backend must be installed beside this application.")
            return
        self.busy = True
        self.buttons()
        self.status.set({"--check":"Downloading / verifying images and device…","--flash":"Clean installation running — do not disconnect USB","--postboot":"Checking cellular configuration…"}[mode])
        self.write("\n=== " + mode + " ===\n")
        self.bar.start(12)
        folder = os.path.abspath(os.path.expanduser(self.folder.get()))
        threading.Thread(target=self.worker,args=(mode,folder),daemon=True).start()

    def worker(self,mode,folder):
        try:
            args = ["bash",str(BACKEND),mode]
            if mode != "--postboot":
                args.append(folder)
            with subprocess.Popen(args, stdin=subprocess.PIPE if mode=="--flash" else subprocess.DEVNULL,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                  errors="replace", bufsize=1, cwd=HERE) as proc:
                # Explicit GUI confirmation supplies the backend's exact consent phrase.
                if mode=="--flash":
                    proc.stdin.write("CLEAN INSTALL\n")
                    proc.stdin.close()
                for line in proc.stdout:
                    self.events.put(("log",line))
                rc = proc.wait()
        except Exception as exc:
            self.events.put(("log",str(exc)+"\n"))
            rc = 1
        self.events.put(("done",(mode,rc)))

    def poll(self):
        try:
            while True:
                kind,value = self.events.get_nowait()
                if kind=="log":
                    self.write(value)
                else:
                    mode,rc = value
                    self.busy = False
                    self.bar.stop()
                    if mode=="--check":
                        self.preflight_ok = rc==0
                    elif mode=="--flash":
                        self.preflight_ok = False
                    if rc==0:
                        self.status.set("Verification passed (not a compatibility certification)" if mode=="--check" else "Completed — review the log for remaining device checks")
                    elif mode=="--postboot" and rc==3:
                        self.status.set("Enable DSDS on the phone, then run Cellular / DSDS again")
                    else:
                        self.status.set("Stopped — review the installation log")
                    self.buttons()
        except queue.Empty:
            pass
        self.root.after(80,self.poll)

    def close(self):
        if self.busy:
            messagebox.showwarning("Operation running","Keep the app open until the operation finishes. Do not disconnect the phone during a flash.")
        else:
            self.root.destroy()

if __name__ == "__main__":
    root = tk.Tk()
    Installer(root)
    root.mainloop()
