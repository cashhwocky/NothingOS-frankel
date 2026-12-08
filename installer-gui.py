#!/usr/bin/env python3
"""Single-action desktop frontend; the backend retains its firmware qualification gate."""
import pathlib
import queue
import subprocess
import threading
import tkinter as tk
from tkinter import ttk, messagebox

HERE = pathlib.Path(__file__).resolve().parent
HOME = pathlib.Path.home()
BACKEND = HERE / "auto-flash.sh"
BG, FG, MUTED, PANEL = "#141416", "#f7f7f7", "#a8a8ab", "#232326"
ASSETS = ("NothingOS-V8-frankel.tar.gz.part000", "NothingOS-V8-frankel.tar.gz.part001",
          "NothingOS-V8-frankel.tar.gz.part002", "SHA256SUMS",
          "NothingOS-V8-frankel-supplement.tar.gz")

def cache_folder():
    default = HOME / "nothingos-v8-release"
    candidates = [default, *sorted(HOME.glob("NothingOS-release.*"))]
    for path in candidates:
        if all((path / name).is_file() for name in ASSETS):
            return path
    return default

class App:
    def __init__(self, root):
        self.root = root
        self.root.title("NOS5 Installer")
        self.root.geometry("560x520")
        self.root.minsize(500, 500)
        self.root.configure(bg=BG)
        self.root.protocol("WM_DELETE_WINDOW", self.close)
        self.busy = False
        self.log = []
        self.events = queue.Queue()
        self.details = None
        self.qualified = (HERE / "validated-firmware.tsv").is_file()
        self.folder = cache_folder()
        style = ttk.Style(root)
        style.theme_use("clam")
        style.configure("Install.TButton", background="#f5f5f5", foreground="#161616",
                        font=("Sans", 15, "bold"), padding=(20, 17), borderwidth=0)
        style.map("Install.TButton", background=[("disabled", "#38383b"), ("active", "#dddddd")],
                  foreground=[("disabled", "#b4b4b6")])
        style.configure("Installer.Horizontal.TProgressbar", troughcolor=PANEL, background="#eeeeee")
        main = tk.Frame(root, bg=BG, padx=44, pady=30)
        main.pack(fill="both", expand=True)
        tk.Label(main, text="N O T H I N G  /  O S", bg=BG, fg=MUTED,
                 font=("Monospace", 11)).pack(pady=(0,12))
        art = tk.Canvas(main, width=150, height=100, bg=BG, highlightthickness=0)
        art.pack()
        for x in range(12,140,8):
            for y in range(12,92,8):
                if ((x-75)/58)**2 + ((y-52)/37)**2 < 1 and (x-75)**2+(y-52)**2>23**2:
                    art.create_oval(x-1.6,y-1.6,x+1.6,y+1.6,fill=FG,outline="")
        art.create_text(75,52,text="5",fill=FG,font=("Sans",35,"bold"))
        tk.Label(main,text="Nothing OS", bg=BG, fg=FG,font=("Sans",28,"bold")).pack()
        tk.Label(main,text="For Google Pixel 10",bg=BG,fg=MUTED,font=("Sans",12)).pack(pady=(4,17))
        self.status = tk.StringVar(value=("Start Nothing OS and connect with USB debugging enabled." if not self.qualified else "Connect your Pixel 10 in Fastboot mode."))
        tk.Label(main,textvariable=self.status,bg=BG,fg=FG,font=("Sans",11),
                 justify="center",wraplength=415).pack(fill="x",pady=(0,14))
        self.button = ttk.Button(main,text="Install NOS5",style="Install.TButton",command=self.begin)
        self.button.pack(fill="x")
        tk.Label(main,text="Clean install • Erases all personal data",bg=BG,fg=MUTED,
                 font=("Sans",10)).pack(pady=(11,4))
        self.bar = ttk.Progressbar(main,mode="indeterminate",style="Installer.Horizontal.TProgressbar")
        self.bar.pack(fill="x",pady=(6,6))
        self.bar.pack_forget()
        self.note = tk.Label(main,text=("Test version • Reinstall on existing V8 only" if not self.qualified else
                                        "Experimental port • firmware checked before installation"),
                             bg=BG,fg=MUTED,font=("Sans",10),wraplength=415)
        self.note.pack(pady=(4,0))
        menu = tk.Menu(root)
        helpmenu = tk.Menu(menu,tearoff=False)
        helpmenu.add_command(label="Technical details",command=self.show_details)
        helpmenu.add_command(label="Cellular setup (after boot)",command=lambda:self.start("--postboot"))
        menu.add_cascade(label="Help",menu=helpmenu)
        root.configure(menu=menu)
        root.after(100,self.poll)

    def begin(self):
        if self.busy:
            return
        if not self.qualified:
            if messagebox.askyesno("Clean reinstall?",
                "This test version reinstalls the archived ROM only on a Pixel 10 already running the matching V8 build. It erases all personal data. Cellular may require enabling DSDS again. Back up your data and confirm you can reactivate your eSIM before continuing.",
                icon="warning", default="no"):
                self.start("--reinstall")
            return
        self.start("--check")

    def start(self, mode):
        if self.busy:
            return
        self.busy = True
        self.button.configure(state="disabled")
        self.status.set({"--check":"Preparing your phone and downloading Nothing OS…",
                         "--flash":"Installing Nothing OS. Keep your phone connected.",
                         "--reinstall":"Verifying and reinstalling Nothing OS. Keep your phone connected.",
                         "--postboot":"Checking cellular service…"}[mode])
        self.bar.pack(fill="x",before=self.note,pady=(6,6))
        self.bar.start(12)
        threading.Thread(target=self.worker,args=(mode,),daemon=True).start()

    def worker(self, mode):
        rc = 1
        try:
            args = ["bash",str(BACKEND),mode]
            if mode != "--postboot":
                args.append(str(self.folder))
            with subprocess.Popen(args, stdin=subprocess.PIPE if mode in ("--flash","--reinstall") else subprocess.DEVNULL,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  text=True, errors="replace", bufsize=1, cwd=HERE) as proc:
                if mode in ("--flash","--reinstall"):
                    proc.stdin.write("CLEAN INSTALL\n")
                    proc.stdin.close()
                for line in proc.stdout:
                    self.events.put(("log",line))
                rc = proc.wait()
        except Exception as exc:
            self.events.put(("log",str(exc)+"\n"))
        self.events.put(("done",(mode,rc)))

    def show_details(self):
        if self.details is not None and self.details.winfo_exists():
            self.details.lift()
            return
        self.details = tk.Toplevel(self.root)
        self.details.title("Technical details")
        self.details.geometry("720x430")
        self.detail_text = tk.Text(self.details,wrap="word",bg=PANEL,fg=FG,font=("Monospace",10))
        self.detail_text.pack(fill="both",expand=True)
        self.detail_text.insert("end","ROM directory: "+str(self.folder)+"\n"+"".join(self.log))
        self.detail_text.configure(state="disabled")

    def poll(self):
        try:
            while True:
                kind,value = self.events.get_nowait()
                if kind=="log":
                    self.log.append(value)
                    if self.details is not None and self.details.winfo_exists():
                        self.detail_text.configure(state="normal")
                        self.detail_text.insert("end",value)
                        self.detail_text.see("end")
                        self.detail_text.configure(state="disabled")
                else:
                    mode,rc = value
                    self.busy=False
                    self.bar.stop()
                    self.bar.pack_forget()
                    self.button.configure(state="normal")
                    if rc==0 and mode=="--check":
                        self.status.set("Files verified. The installer will check compatibility before writing.")
                        if messagebox.askyesno("Erase your phone?",
                            "This clean installation erases all personal data. Confirm your backup, eSIM recovery access, and compatible recovery option. Continue?",
                            icon="warning",default="no"):
                            self.start("--flash")
                        else:
                            self.status.set("Installation cancelled. Your phone has not been changed.")
                    elif rc==0 and mode in ("--flash","--reinstall"):
                        self.status.set("Installation commands completed. Complete setup and check cellular service. See Help if needed.")
                    elif rc==0 and mode=="--postboot":
                        self.status.set("SIM detected. Test a call and mobile data.")
                    elif rc==3 and mode=="--postboot":
                        self.status.set("Enable DSDS on your phone, then run Cellular setup again.")
                    else:
                        self.status.set("Could not continue. See Help > Technical details.")
                        messagebox.showerror("Operation stopped","The operation stopped. See Help > Technical details for the reason. If flashing had begun, do not reboot blindly.")
        except queue.Empty:
            pass
        self.root.after(100,self.poll)

    def close(self):
        if self.busy:
            messagebox.showwarning("Operation running","Keep this window open until the operation finishes.")
        else:
            self.root.destroy()

if __name__ == "__main__":
    root=tk.Tk()
    App(root)
    root.mainloop()
