#!/usr/bin/env python3
"""Packs every mod in mods-src into mods/<id>-<version>.zip and writes pack.json.

    python3 tools/build.py              pack the mods
    python3 tools/build.py --launcher   also build the launcher first (needs the .NET SDK)

A version that is already in mods/ is never changed: raise "version" in its mod.json instead.
"""
import hashlib, io, json, pathlib, re, shutil, subprocess, sys, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
UE4SS = {
    "version": "4.0.0",
    "url": "https://github.com/UE4SS-RE/RE-UE4SS/releases/download/v4.0.0/UE4SS_v4.0.0.zip",
    "sha256": "251ad0d1381a241750e036f5918cbf2b5d7ec58ebc608cb2dd09d459d0c81e45",
}

def sha(data): return hashlib.sha256(data).hexdigest()

def git_has(path): return path.exists() and subprocess.run(["git", "cat-file", "-e", f"HEAD:{path.relative_to(ROOT).as_posix()}"], cwd=ROOT, capture_output=True).returncode == 0

def pack(folder):
    info = json.loads((folder / "mod.json").read_text("utf-8"))
    kit = info.pop("kit", [])
    files = {str(path.relative_to(folder)).replace("\\", "/"): path.read_bytes() for path in folder.rglob("*") if path.is_file()}
    for part in kit: files[f"Scripts/{part}.lua"] = (ROOT / "kit" / f"{part}.lua").read_bytes()
    files["LICENSE-ThirdParty.txt"] = (ROOT / "kit" / "LICENSE-ThirdParty.txt").read_bytes()
    files["mod.json"] = (json.dumps(info, indent=2, ensure_ascii=False) + "\n").encode()
    files["enabled.txt"] = b""
    version = files.get("Scripts/version.lua")
    if version is not None and version.decode().strip() != f'return "{info["version"]}"': sys.exit(f"{info['id']}: version.lua and mod.json don't match")
    data = io.BytesIO()
    with zipfile.ZipFile(data, "w", zipfile.ZIP_DEFLATED) as archive:
        for name in sorted(files):   # a fixed date, so the same files always make the same zip
            entry = zipfile.ZipInfo(f"{info['id']}/{name}", (2026, 1, 1, 0, 0, 0))
            entry.compress_type, entry.external_attr = zipfile.ZIP_DEFLATED, 0o644 << 16
            archive.writestr(entry, files[name])
    data = data.getvalue()
    target = ROOT / "mods" / f"{info['id']}-{info['version']}.zip"
    if git_has(target) and target.read_bytes() != data: sys.exit(f"{target.name} is already released and its content changed. Raise the version in mod.json.")
    target.parent.mkdir(exist_ok=True)
    target.write_bytes(data)
    return {**info, "url": f"mods/{target.name}", "sha256": sha(data)}

def main():
    exe = ROOT / "MiseryModpack.exe"
    if "--launcher" in sys.argv:
        subprocess.run(["dotnet", "build", "-c", "Release", "--nologo", "-v", "q"], cwd=ROOT / "launcher", check=True)
        shutil.copy(ROOT / "launcher/bin/Release/net48/MiseryModpack.exe", exe)
    listing = ROOT / "pack.json"
    old = json.loads(listing.read_text("utf-8")) if listing.exists() else {"mods": []}
    fresh = {mod["id"]: mod for mod in (pack(folder) for folder in sorted((ROOT / "mods-src").iterdir()) if (folder / "mod.json").exists())}
    def number(version): return [int(part) for part in version.split(".")]
    mods = []
    for mod in old["mods"]:   # mods and newer versions that were uploaded through the launcher stay
        mine = fresh.pop(mod["id"], None)
        mods.append(mine if mine and number(mine["version"]) >= number(mod["version"]) else mod)
    mods += fresh.values()
    launcher = re.search(r"<Version>([\d.]+)</Version>", (ROOT / "launcher/MiseryModpack.csproj").read_text("utf-8")).group(1)
    build = ROOT / "launcher-versions" / f"{exe.stem}-{launcher}.exe"
    if git_has(build) and build.read_bytes() != exe.read_bytes(): sys.exit(f"Launcher {launcher} is already released and it changed. Raise <Version> in launcher/MiseryModpack.csproj.")
    build.parent.mkdir(exist_ok=True)
    shutil.copy(exe, build)
    result = {"format": 1, "name": "MISERY Modpack", "launcher": {"version": launcher, "url": f"launcher-versions/{build.name}", "sha256": sha(exe.read_bytes())}, "ue4ss": UE4SS, "mods": mods}
    listing.write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", "utf-8")
    for mod in mods: print(mod["id"], mod["version"])

main()
