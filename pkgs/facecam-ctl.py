#!/usr/bin/env python3
"""Facecam Controls: live sliders for the Elgato Facecam's UVC controls.

Talks to the real camera node (not the v4l2loopback copy) through v4l2-ctl, so it
keeps working while facecam-bridge / Teams / Chrome are streaming. Controls are
discovered from the device, so nothing here is hardcoded to specific settings.
"""
import os
import re
import subprocess
import tkinter as tk
from tkinter import ttk

V4L2 = os.environ.get("V4L2_CTL", "v4l2-ctl")
SYSFS = "/sys/class/video4linux"

CTRL_RE = re.compile(r"^\s*(\w+)\s+0x[0-9a-fA-F]+\s+\((\w+)\)\s*:\s*(.*)$")
MENU_RE = re.compile(r"^\s+(\d+):\s*(.*)$")
KV_RE = re.compile(r"(\w+)=(-?\d+)")


def find_device():
    """The Facecam's capture node (index 0), skipping the loopback copy."""
    try:
        nodes = sorted(os.listdir(SYSFS), key=lambda n: int(n[5:]))
    except OSError:
        return None
    for node in nodes:
        try:
            with open(f"{SYSFS}/{node}/name") as f:
                name = f.read().strip().lower()
            with open(f"{SYSFS}/{node}/index") as f:
                index = f.read().strip()
        except OSError:
            continue
        if "facecam" in name and "converted" not in name and index == "0":
            return f"/dev/{node}"
    return None


def read_controls(dev):
    """Return an ordered dict: name -> {type, min, max, step, default, value, inactive, menu}."""
    out = subprocess.run([V4L2, "-d", dev, "--list-ctrls-menus"],
                         capture_output=True, text=True).stdout
    ctrls = {}
    last = None
    for line in out.splitlines():
        m = CTRL_RE.match(line)
        if m:
            name, ctype, rest = m.groups()
            vals = {k: int(v) for k, v in KV_RE.findall(rest)}
            ctrls[name] = {
                "type": ctype,
                "min": vals.get("min", 0),
                "max": vals.get("max", 1),
                "step": max(vals.get("step", 1), 1),
                "default": vals.get("default", 0),
                "value": vals.get("value", 0),
                "inactive": "inactive" in rest or "disabled" in rest,
                "menu": {},
            }
            last = name
            continue
        m = MENU_RE.match(line)
        if m and last and ctrls[last]["type"] == "menu":
            ctrls[last]["menu"][int(m.group(1))] = m.group(2).strip()
    return ctrls


def set_control(dev, name, value):
    subprocess.run([V4L2, "-d", dev, f"--set-ctrl={name}={int(value)}"],
                   capture_output=True, text=True)


BG = "#1b1d23"
PANEL = "#272a33"
FG = "#e4e6eb"
MUTED = "#7d8290"
ACCENT = "#4da3ff"


def apply_dark_theme(root):
    """Dark ttk (clam) theme plus styled sliders."""
    root.configure(bg=BG)
    st = ttk.Style(root)
    st.theme_use("clam")
    st.configure(".", background=BG, foreground=FG, fieldbackground=PANEL,
                 bordercolor=PANEL, lightcolor=PANEL, darkcolor=PANEL,
                 troughcolor=PANEL, focuscolor=BG)
    st.map(".", foreground=[("disabled", MUTED)])
    st.configure("TButton", background=PANEL, foreground=FG, padding=(12, 6), borderwidth=0)
    st.map("TButton", background=[("active", "#343846"), ("pressed", ACCENT)])
    st.configure("TCheckbutton", background=BG, foreground=FG, indicatorbackground=PANEL,
                 indicatorforeground=ACCENT)
    st.map("TCheckbutton", background=[("active", BG)],
           indicatorbackground=[("selected", ACCENT), ("disabled", BG)])
    st.configure("TCombobox", background=PANEL, foreground=FG, fieldbackground=PANEL,
                 arrowcolor=FG, selectbackground=PANEL, selectforeground=FG)
    st.map("TCombobox", fieldbackground=[("readonly", PANEL), ("disabled", BG)],
           foreground=[("disabled", MUTED)], arrowcolor=[("disabled", MUTED)])
    st.configure("Horizontal.TScale", background=ACCENT, troughcolor=PANEL,
                 bordercolor=PANEL, lightcolor=ACCENT, darkcolor=ACCENT)
    st.map("Horizontal.TScale", background=[("disabled", MUTED), ("active", "#7bb9ff")],
           lightcolor=[("disabled", MUTED)], darkcolor=[("disabled", MUTED)])
    # Dropdown list of the comboboxes
    root.option_add("*TCombobox*Listbox.background", PANEL)
    root.option_add("*TCombobox*Listbox.foreground", FG)
    root.option_add("*TCombobox*Listbox.selectBackground", ACCENT)
    root.option_add("*TCombobox*Listbox.selectForeground", BG)


def pretty(name):
    return name.replace("_", " ").replace("absolute", "").strip().title()


class App(tk.Tk):
    def __init__(self, dev):
        super().__init__()
        self.title("Facecam Controls")
        self.resizable(False, False)
        apply_dark_theme(self)
        self.dev = dev
        self.widgets = {}   # name -> (widget, variable, ctrl)
        self.pending = {}   # name -> after id (debounce)
        self.updating = False

        pad = {"padx": 12, "pady": 4}
        ttk.Label(self, text=f"Elgato Facecam  ({dev})",
                  font=("TkDefaultFont", 11, "bold")).grid(row=0, column=0, columnspan=2,
                                                            sticky="w", padx=12, pady=(12, 6))
        self.body = ttk.Frame(self)
        self.body.grid(row=1, column=0, columnspan=2, sticky="nsew")
        self.build()

        bar = ttk.Frame(self)
        bar.grid(row=2, column=0, columnspan=2, sticky="ew", padx=12, pady=12)
        ttk.Button(bar, text="Reset to defaults", command=self.reset).pack(side="left")
        ttk.Button(bar, text="Refresh", command=self.refresh).pack(side="left", padx=8)
        self.status = ttk.Label(bar, text="", foreground=MUTED)
        self.status.pack(side="right")

        # The window size gets locked before the themed widgets finish laying out, which
        # clips the button bar. Re-fit once layout has settled (and after each rebuild).
        self.after(200, self.fit)

    def build(self):
        for child in self.body.winfo_children():
            child.destroy()
        self.widgets.clear()
        ctrls = read_controls(self.dev)
        row = 0
        for name, c in ctrls.items():
            ttk.Label(self.body, text=pretty(name)).grid(row=row, column=0, sticky="w",
                                                          padx=(12, 8), pady=4)
            if c["type"] == "int":
                var = tk.DoubleVar(value=c["value"])
                box = ttk.Frame(self.body)
                val = ttk.Label(box, width=5, anchor="e", text=str(c["value"]))
                w = ttk.Scale(box, from_=c["min"], to=c["max"], length=260, variable=var,
                              command=lambda _v, n=name: self.on_slide(n))
                w.pack(side="left")
                val.pack(side="left", padx=(8, 0))
                c["label"] = val
                c["box"] = box
            elif c["type"] == "bool":
                var = tk.IntVar(value=c["value"])
                w = ttk.Checkbutton(self.body, variable=var, text="On",
                                    command=lambda n=name: self.on_discrete(n))
            elif c["type"] == "menu":
                var = tk.StringVar()
                labels = [f"{k}: {v}" for k, v in sorted(c["menu"].items())]
                w = ttk.Combobox(self.body, values=labels, textvariable=var,
                                 state="readonly", width=24)
                var.set(f"{c['value']}: {c['menu'].get(c['value'], '')}")
                w.bind("<<ComboboxSelected>>", lambda _e, n=name: self.on_discrete(n))
            else:
                continue
            (c.get("box") or w).grid(row=row, column=1, sticky="ew", padx=(0, 12), pady=4)
            self.widgets[name] = (w, var, c)
            self.set_state(w, c["inactive"])
            row += 1
        if not self.widgets:
            ttk.Label(self.body, text="No controls found.").grid(row=0, column=0, **{"padx": 12, "pady": 12})

    @staticmethod
    def set_state(w, inactive):
        if isinstance(w, ttk.Combobox):
            w.config(state="disabled" if inactive else "readonly")
        else:
            w.state(["disabled"] if inactive else ["!disabled"])

    def value_of(self, name):
        _w, var, c = self.widgets[name]
        if c["type"] == "menu":
            return int(var.get().split(":")[0])
        v = float(var.get())
        if c["type"] == "int":
            step = c["step"]
            v = c["min"] + round((v - c["min"]) / step) * step
            c["label"].config(text=str(int(v)))
        return int(v)

    def on_slide(self, name):
        if self.updating:
            return
        if name in self.pending:
            self.after_cancel(self.pending[name])
        self.pending[name] = self.after(60, lambda: self.apply(name))

    def on_discrete(self, name):
        if not self.updating:
            self.apply(name, refresh_states=True)

    def apply(self, name, refresh_states=False):
        self.pending.pop(name, None)
        set_control(self.dev, name, self.value_of(name))
        self.status.config(text=f"{pretty(name)} = {self.value_of(name)}")
        if refresh_states:
            self.refresh_states()

    def refresh_states(self):
        """Update enabled/disabled state (e.g. manual exposure) without moving sliders."""
        try:
            ctrls = read_controls(self.dev)
        except OSError:
            return
        for name, (w, _var, c) in self.widgets.items():
            if name in ctrls:
                c["inactive"] = ctrls[name]["inactive"]
                self.set_state(w, c["inactive"])

    def fit(self):
        self.update_idletasks()
        self.geometry(f"{self.winfo_reqwidth()}x{self.winfo_reqheight()}")

    def refresh(self):
        self.updating = True
        self.build()
        self.updating = False
        self.after(100, self.fit)
        self.status.config(text="Refreshed")

    def reset(self):
        # Booleans and menus first so dependent sliders (exposure, white balance) become active.
        order = sorted(self.widgets.items(), key=lambda kv: kv[1][2]["type"] == "int")
        for name, (_w, _var, c) in order:
            if c["type"] != "int" or not c["inactive"]:
                set_control(self.dev, name, c["default"])
        self.refresh()
        self.status.config(text="Reset to defaults")


def main():
    dev = find_device()
    if dev is None:
        root = tk.Tk()
        root.title("Facecam Controls")
        apply_dark_theme(root)
        ttk.Label(root, text="Elgato Facecam not found.\nIs it plugged in?",
                  padding=24).pack()
        ttk.Button(root, text="Close", command=root.destroy).pack(pady=(0, 16))
        root.mainloop()
        return
    App(dev).mainloop()


if __name__ == "__main__":
    main()
