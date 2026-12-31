"""Build the addon and optional Windows companion from a clean Git checkout."""
import hashlib
import os
from pathlib import Path
import re
import subprocess
import zipfile

root = Path(__file__).resolve().parents[1]
addon = root / "NativeEconomy"
out = root / "dist"


if subprocess.check_output(["git", "status", "--porcelain"], cwd=root):
    raise SystemExit("Package a clean checkout so source and build metadata agree.")
toc = addon / "NativeEconomy.toc"
lines = toc.read_text(encoding="utf-8").splitlines()
version = next(s.split()[-1] for s in lines if s.startswith("## Version:"))
if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
    raise SystemExit("Expected a numeric release version.")
if not (addon / "Data.lua").read_bytes().rstrip().endswith(b"ns.data = nil"):
    raise SystemExit("Refusing to package a local market download.")
files = [toc.name, "Bindings.xml"] + [s for s in lines if s and not s.startswith("#")]
if len(files) != len(set(files)) or set(files) != {toc.name, "Bindings.xml", *(p.name for p in addon.glob("*.lua"))}:
    raise SystemExit("Check the Lua file list in NativeEconomy.toc.")
out.mkdir(exist_ok=True)
archive = out / f"NativeEconomy-{version}.zip"
with zipfile.ZipFile(archive, "w") as package:
    for name in files:
        entry = zipfile.ZipInfo(f"NativeEconomy/{name}")
        entry.create_system = 3
        entry.external_attr = 0o100644 << 16
        package.writestr(entry, (addon / name).read_bytes(), zipfile.ZIP_DEFLATED, 9)

exe = out / "NativeEconomy-Companion.exe"
subprocess.run(["go", "build", "-trimpath", "-ldflags=-H=windowsgui -s -w", "-o", str(exe), "."],
               cwd=root / "tools/companion", check=True,
               env=dict(os.environ, GOOS="windows", GOARCH="amd64", CGO_ENABLED="0"))
with (out / "SHA256SUMS.txt").open("w", encoding="ascii", newline="\n") as checksums:
    for path in (archive, exe):
        print(hashlib.sha256(path.read_bytes()).hexdigest(), path.name, sep="  ", file=checksums)
