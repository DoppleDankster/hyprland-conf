#!/usr/bin/env python3
"""System stats for the bar, as one line of JSON.

{"cpu": 12.3, "cpuTemp": 52.6,
 "ram": {"used": 8.1, "total": 31.2, "pct": 26.0},            # GiB
 "gpu": {"name": "...", "util": 35, "memUsed": 2.5, "memTotal": 16.0, "temp": 35},  # GiB, °C (null if no NVIDIA)
 "disks": [{"mount": "/", "used": 239, "total": 688, "pct": 37}, …],   # GB
 "top": [{"name": "brave", "cpu": 12.0, "mem": 3.1}, …]}       # 5 busiest processes (% of one core summed / % RAM)

Takes about half a second (CPU usage is measured over that time).
"""
import json
import os
import subprocess

import psutil

GiB = 1024 ** 3
DISKS = ["/", "/home"]


def gpu():
    try:
        out = subprocess.run(
            ["nvidia-smi", "--query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu",
             "--format=csv,noheader,nounits"],
            capture_output=True, text=True, timeout=3, check=True).stdout.strip().splitlines()[0]
        name, util, used, total, temp = [x.strip() for x in out.split(",")]
        return {"name": name, "util": int(util), "memUsed": round(int(used) / 1024, 1),
                "memTotal": round(int(total) / 1024, 1), "temp": int(float(temp))}
    except Exception:
        return None


def cpu_temp():
    temps = psutil.sensors_temperatures()
    for chip in ("k10temp", "coretemp", "zenpower"):
        for t in temps.get(chip, []):
            if t.label in ("Tctl", "Package id 0", "Tdie", ""):
                return round(t.current, 1)
    return None


def main():
    # Prime per-process counters, then measure everything over the same 0.5 s
    me = os.getpid()
    procs = [p for p in psutil.process_iter(["name"]) if p.pid != me]  # skip this script
    for p in procs:
        try:
            p.cpu_percent(None)
        except psutil.Error:
            pass
    cpu = psutil.cpu_percent(interval=0.5)

    # Group by process name (browsers run dozens of processes)
    by_name = {}
    for p in procs:
        try:
            c = p.cpu_percent(None)
            m = p.memory_percent()
        except psutil.Error:
            continue
        name = (p.info.get("name") or "?")
        e = by_name.setdefault(name, [0.0, 0.0])
        e[0] += c
        e[1] += m
    top = sorted(by_name.items(), key=lambda kv: kv[1][0], reverse=True)[:5]

    vm = psutil.virtual_memory()
    disks = []
    for mnt in DISKS:
        try:
            d = psutil.disk_usage(mnt)
            disks.append({"mount": mnt, "used": round(d.used / 1e9), "total": round(d.total / 1e9),
                          "pct": round(d.percent)})
        except OSError:
            pass

    print(json.dumps({
        "cpu": round(cpu, 1),
        "cpuTemp": cpu_temp(),
        "ram": {"used": round((vm.total - vm.available) / GiB, 1), "total": round(vm.total / GiB, 1),
                "pct": round(vm.percent, 1)},
        "gpu": gpu(),
        "disks": disks,
        "top": [{"name": n, "cpu": round(v[0], 1), "mem": round(v[1], 1)} for n, v in top],
    }))


if __name__ == "__main__":
    main()
