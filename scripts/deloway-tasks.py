#!/usr/bin/env python3
"""DeloWay task manager feed — one JSON line every 2 s while the Tasks page is open.

  apps        programs with a window: each window owner plus everything it started
              (browser tabs, helpers), summed
  background  the user's other processes, grouped by name
  services    running systemd --user services (refreshed every ~10 s)

Only the current user's processes are listed (nothing else can be ended without root).
CPU is the share of the whole machine (100 % = every core busy); memory is resident MB.
`protected` marks what the session needs (compositor, shell, audio, D-Bus…): the page
offers no "end" button for those.
"""
import json
import os
import subprocess
import sys
import time

UID = os.getuid()
CLK = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
NCPU = os.cpu_count() or 1
SELF = os.getpid()

PROTECTED = {
    "Hyprland", "hyprland", "quickshell", "qs", "systemd", "dbus-daemon", "dbus-broker",
    "dbus-broker-lau", "pipewire", "pipewire-pulse", "wireplumber", "xdg-desktop-portal",
    "xdg-desktop-por", "xdg-document-portal", "xdg-permission-store", "hyprpolkitagent",
    "Xwayland", "gnome-keyring-daemon", "gnome-keyring-d", "at-spi-bus-launcher",
    "at-spi-bus-laun", "at-spi2-registryd", "at-spi2-registr", "sddm-helper", "(sd-pam)",
    "deloway-tasks.py", "deloway-hardware.py", "deloway-wallpaper-daemon.py",
}
PROTECTED_UNITS = ("pipewire", "wireplumber", "dbus", "xdg-", "at-spi", "systemd-", "gvfs",
                   "dconf", "gcr-ssh-agent", "p11-kit")


def windows():
    """{pid: (class, title)} of window owners."""
    try:
        out = subprocess.run(["hyprctl", "-j", "clients"], capture_output=True, text=True, timeout=2).stdout
        return {c["pid"]: (c.get("class") or "", c.get("title") or "") for c in json.loads(out) if c.get("pid", 0) > 0}
    except Exception:
        return {}


def read_procs():
    """{pid: {name, ppid, ticks, rss}} for this user's processes."""
    procs = {}
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        pid = int(d)
        try:
            if os.stat("/proc/" + d).st_uid != UID:
                continue
            with open("/proc/" + d + "/stat") as f:
                raw = f.read()
            lp, rp = raw.index("("), raw.rindex(")")
            name = raw[lp + 1:rp]
            fields = raw[rp + 2:].split()
            with open("/proc/" + d + "/cmdline", "rb") as f:
                argv = [a.decode(errors="replace") for a in f.read().split(b"\0") if a]
            if not argv:                       # kernel thread / zombie
                continue
            # Interpreters show their script: "python3 foo.py" → "foo.py".
            if name.startswith(("python", "node", "perl", "ruby", "bash", "sh")) and len(argv) > 1 \
                    and not argv[1].startswith("-"):
                name = os.path.basename(argv[1])
            with open("/proc/" + d + "/statm") as f:
                rss = int(f.read().split()[1]) * PAGE
            procs[pid] = {"name": name, "ppid": int(fields[1]),
                          "ticks": int(fields[11]) + int(fields[12]), "rss": rss}
        except Exception:
            continue
    return procs


def services(prev, dt):
    """Running user services with CPU % (from CPUUsageNSec deltas) and memory."""
    try:
        units = subprocess.run(
            ["systemctl", "--user", "list-units", "--type=service", "--state=running", "--no-legend", "--plain"],
            capture_output=True, text=True, timeout=3).stdout.split("\n")
        units = [u.split()[0] for u in units if u.strip()]
        if not units:
            return [], {}
        out = subprocess.run(["systemctl", "--user", "show", "-p", "Id,Description,MemoryCurrent,CPUUsageNSec"] + units,
                             capture_output=True, text=True, timeout=3).stdout
    except Exception:
        return [], prev
    res, cur, block = [], {}, {}
    for line in out.split("\n") + [""]:
        if line.strip():
            k, _, v = line.partition("=")
            block[k] = v
            continue
        if block.get("Id"):
            unit = block["Id"]
            ns = int(block["CPUUsageNSec"]) if block.get("CPUUsageNSec", "").isdigit() else 0
            mem = int(block["MemoryCurrent"]) if block.get("MemoryCurrent", "").isdigit() else 0
            cur[unit] = ns
            cpu = 0.0
            if unit in prev and dt > 0:
                cpu = max(0.0, (ns - prev[unit]) / 1e9 / dt * 100.0 / NCPU)
            res.append({"unit": unit, "name": unit[:-len(".service")] if unit.endswith(".service") else unit,
                        "description": block.get("Description", ""), "cpu": round(cpu, 1),
                        "mem": round(mem / 1048576), "protected": unit.startswith(PROTECTED_UNITS)})
        block = {}
    res.sort(key=lambda s: (-s["cpu"], -s["mem"]))
    return res, cur


def main():
    once = "--once" in sys.argv
    prev, prev_t = {}, None
    svc, svc_prev, svc_t = [], {}, None
    wins, tick = {}, 0
    while True:
        now = time.time()
        if tick % 2 == 0:
            wins = windows()
        procs = read_procs()
        dt = (now - prev_t) if prev_t else 0
        apps, bg = {}, {}
        for pid, p in procs.items():
            if pid == SELF:
                continue
            cpu = 0.0
            if dt > 0 and pid in prev:
                cpu = max(0.0, (p["ticks"] - prev[pid]) / CLK / dt * 100.0 / NCPU)
            # The window owner this process belongs to (itself or an ancestor).
            owner, q, hops = None, pid, 0
            while q in procs and hops < 64:
                if q in wins:
                    owner = q
                    break
                q, hops = procs[q]["ppid"], hops + 1
            if owner is not None:
                cls, title = wins[owner]
                g = apps.setdefault(owner, {"key": "app:" + str(owner), "name": cls, "cls": cls, "title": title,
                                            "pids": [], "cpu": 0.0, "mem": 0, "protected": cls in PROTECTED})
            else:
                g = bg.setdefault(p["name"], {"key": "bg:" + p["name"], "name": p["name"], "cls": "", "title": "",
                                              "pids": [], "cpu": 0.0, "mem": 0, "protected": p["name"] in PROTECTED})
            g["pids"].append(pid)
            g["cpu"] += cpu
            g["mem"] += p["rss"]
        prev, prev_t = {pid: p["ticks"] for pid, p in procs.items()}, now

        if tick % 5 == 0:
            svc, svc_prev = services(svc_prev, (now - svc_t) if svc_t else 0)
            svc_t = now

        def finish(groups, limit):
            out = []
            for g in groups.values():
                g["cpu"] = round(g["cpu"], 1)
                g["mem"] = round(g["mem"] / 1048576)
                g["count"] = len(g["pids"])
                out.append(g)
            out.sort(key=lambda g: (-g["cpu"], -g["mem"]))
            return out[:limit]

        payload = {"apps": finish(apps, 30), "background": finish(bg, 60), "services": svc}
        try:
            print(json.dumps(payload, ensure_ascii=False), flush=True)
        except BrokenPipeError:
            return
        tick += 1
        if once and tick >= 2:
            return
        time.sleep(2.0 if tick > 1 else 0.6)   # the first CPU figures come quickly


if __name__ == "__main__":
    main()
