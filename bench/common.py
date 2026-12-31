"""Paths and helpers shared by the benchmark scripts. Standard library only (Python 3.11+)."""
import datetime
import hashlib
import json
import os
import platform
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BENCH = ROOT / "bench"
OUT = ROOT / "build/bench"                  # downloads, logs, results: gitignored
RESULTS = OUT / "results"
LOGS = OUT / "logs"
MINECRAFT = Path(os.environ.get("MCASM_MINECRAFT_DIR") or Path.home() / "Library/Application Support/minecraft")
VERSION = "26.4.1"
CLIENT_SHA1 = "c51ee711a01fe08367403248f57ab6be85b372ac"
JAVA_HOME = Path(os.environ.get("BENCH_JAVA_HOME") or "/Library/Java/JavaVirtualMachines/jdk-25.jdk/Contents/Home")


def digest(path, algorithm="sha256"):
    with open(path, "rb") as f:
        return hashlib.file_digest(f, algorithm).hexdigest()


def client_jar():
    """The player's own 26.4.1 client jar, under whatever name an installed version keeps it. Read only."""
    for jar in sorted((MINECRAFT / "versions").glob("*/*.jar")):
        if jar.stat().st_size == 42629497 and digest(jar, "sha1") == CLIENT_SHA1:
            return jar
    raise SystemExit(f"no Minecraft {VERSION} client jar under {MINECRAFT}/versions")


def manifest():
    return json.loads((MINECRAFT / f"versions/{VERSION}/{VERSION}.json").read_text())


def machine():
    q = lambda *c: subprocess.run(c, capture_output=True, text=True).stdout.strip()
    return {"cpu": q("sysctl", "-n", "machdep.cpu.brand_string"), "ram_gb": int(q("sysctl", "-n", "hw.memsize")) >> 30,
            "macos": platform.mac_ver()[0], "power": q("pmset", "-g", "batt").splitlines()[0]}


def load():
    return round(os.getloadavg()[0], 2)


def now():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def save(name, data):
    RESULTS.mkdir(parents=True, exist_ok=True)
    path = RESULTS / f"{name}.json"
    path.write_text(json.dumps(data, indent=1) + "\n")
    print("wrote", path)
