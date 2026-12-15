"""Split a Godot 4.7 Web export into regular PCKs without changing a resource.

The art packs contain only imported binaries. Keep .import sidecars,
scripts, UID remaps, sound and project settings together in the main pack.
No optional dependencies. Run with --check to verify a checkout without Godot.
"""
import argparse
import collections
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
WEB = ROOT / "docs/play"
HEADER = struct.Struct("<4s5I2Q")
COUNT = struct.Struct("<I")
RECORD = struct.Struct("<QQ16sI")
PACKS = ("index.pck", "models.pck", "models-2.pck", "portraits.pck")
CONFIG = re.compile(r"^const GODOT_CONFIG = (\{.*\});$", re.MULTILINE)
MAX_FILE = 100 * 1024 * 1024


def checked(condition, message):
    if not condition:
        raise ValueError(message)


def imported_scene(path):
    return path.startswith(".godot/imported/") and ".glb-" in path and path.endswith(".scn")


def model_pack(path):
    # Chromium can decline to cache a single large file. Split by stable
    # model name so a changed mesh and its textures only refresh one pack.
    stem = Path(path).name.split(".", 1)[0]
    model = stem.removesuffix("_shade").removesuffix("_deck_mask")
    return "models.pck" if hashlib.sha256(model.encode()).digest()[0] & 1 else "models-2.pck"


def group(path):
    if path.startswith(".godot/imported/"):
        texture = path.endswith(".ctex") and ("_shade.png-" in path or "_deck_mask.png-" in path)
        if imported_scene(path) or texture:
            return model_pack(path)
        if path.endswith(".ctex") and re.search(r"_(beauty|plan|thumb|profile)\.png-", path):
            return "portraits.pck"
    return "index.pck"


def read_pack(path):
    """Read Godot 4.7's standalone, unencrypted v4 format with relative offsets."""
    data = memoryview(path.read_bytes())
    magic, version, major, minor, _, flags, base, directory = HEADER.unpack_from(data)
    checked((magic, version, major, minor, flags) == (b"GDPC", 4, 4, 7, 2),
            f"{path} is not a supported Godot 4.7 pack")
    checked(HEADER.size <= base <= directory < len(data), f"{path} has an invalid directory")
    count, = COUNT.unpack_from(data, directory)
    cursor = directory + COUNT.size
    entries = {}
    for _ in range(count):
        size, = COUNT.unpack_from(data, cursor)
        cursor += COUNT.size
        name = bytes(data[cursor:cursor+size]).rstrip(b"\0").decode("utf-8")
        checked(name and name not in entries, f"{path} has an empty or repeated name {name!r}")
        cursor += size
        offset, length, digest, attributes = RECORD.unpack_from(data, cursor)
        cursor += RECORD.size
        start = base + offset
        checked(attributes == 0 and start + length <= directory, f"Invalid entry {name} in {path}")
        payload = data[start:start+length]
        checked(hashlib.md5(payload).digest() == digest, f"Checksum mismatch in {path} for {name}")
        entries[name] = (digest, payload)
    checked(cursor == len(data), f"Unexpected data after the directory of {path}")
    return data[:base], entries


def write_pack(path, header, entries):
    # Sorting the bodies as well as the index keeps the art files byte-stable
    # across exports even if the engine changes its internal traversal order.
    rows = bytearray(COUNT.pack(len(entries)))
    with path.open("wb") as out:
        out.write(header)
        for name, (digest, payload) in sorted(entries.items()):
            label = name.encode("utf-8")
            label += bytes(-len(label) % 4)
            rows += COUNT.pack(len(label)) + label
            rows += RECORD.pack(out.tell() - len(header), len(payload), digest, 0)
            out.write(payload)
            out.write(bytes(-out.tell() % 16))
        offset = out.tell()
        out.write(rows)
        out.seek(HEADER.size - 8)
        out.write(struct.pack("<Q", offset))


def sizes(folder):
    result = {}
    for name in PACKS:
        path = folder / name
        size = path.stat().st_size
        checked(0 < size < MAX_FILE, f"{name} is empty or has reached the GitHub file size limit")
        tag = hashlib.sha256(path.read_bytes()).hexdigest()[:16]
        result[f"{name}?v={tag}"] = size
    result["index.wasm"] = (WEB / "index.wasm").stat().st_size
    return result


def export_identity(name, item):
    """Ignore UID table order across machines, while checking every ID and path."""
    digest, payload = item
    if name != ".godot/uid_cache.bin":
        return digest
    count, = COUNT.unpack_from(payload)
    cursor = COUNT.size
    record = struct.Struct("<QI")
    links = {}
    for _ in range(count):
        uid, size = record.unpack_from(payload, cursor)
        cursor += record.size
        checked(uid not in links and size and cursor + size <= len(payload), "Invalid Web UID table")
        links[uid] = bytes(payload[cursor:cursor+size])
        cursor += size
    checked(cursor == len(payload), "Unexpected data after the Web UID table")
    return links


def check_export(published, current):
    """Compare validated resource identities from independent exports."""
    failures = []
    for name in sorted(published.keys() | current.keys()):
        if name not in published:
            failures.append(f"missing {name}")
        elif name not in current:
            failures.append(f"obsolete {name}")
        # Godot assigns fresh subresource IDs to imported GLBs. Still require
        # every scene and its import sidecar, and check every pack's checksum.
        elif published[name] != current[name] and not imported_scene(name):
            failures.append(f"stale {name}")
            if name == ".godot/uid_cache.bin":
                for uid, path in sorted(published[name].items() ^ current[name].items())[:10]:
                    failures.append(f"UID {uid} differs for {path!r}")
    if failures:
        raise ValueError("Run tools/web/build_web.sh to refresh the browser release.\n"
                         + "\n".join(failures))


def verify(folder, original=None):
    seen = {}
    for pack in PACKS:
        _, entries = read_pack(folder / pack)
        checked(entries, f"{pack} has no resources")
        for name, (digest, payload) in entries.items():
            checked(name not in seen and group(name) == pack, f"{name} is misplaced in {pack}")
            seen[name] = export_identity(name, (digest, payload))
            if original is not None:
                checked(original.get(name) == (digest, payload), f"Resource changed during export: {name}")
        print(f"{pack:16} {len(entries):4} entries   {(folder / pack).stat().st_size:>10,} bytes")
    checked("project.binary" in seen, "Missing project settings")
    if original is not None:
        checked(seen.keys() == original.keys(), "The packs do not cover the full export")
    html = (folder / "index.html").read_text(encoding="utf-8")
    config = json.loads(CONFIG.search(html)[1])
    checked(config["fileSizes"] == sizes(folder), "Rebuild web packs to refresh download sizes and versions")
    return seen


def split(full, folder):
    header, entries = read_pack(full)
    parts = collections.defaultdict(dict)
    for name, item in entries.items():
        parts[group(name)][name] = item
    for pack in PACKS:
        write_pack(folder / pack, header, parts[pack])
    html = (WEB / "index.html").read_text(encoding="utf-8")
    config = json.loads(CONFIG.search(html)[1])
    config["fileSizes"] = sizes(folder)
    encoded = json.dumps(config, separators=(",", ":"))
    updated, count = CONFIG.subn(lambda _: f"const GODOT_CONFIG = {encoded};", html)
    checked(count == 1, "Expected one loader configuration")
    (folder / "index.html").write_text(updated, encoding="utf-8")
    verify(folder, entries)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--check-export", action="store_true",
                       help="check committed packs against a fresh Godot export without publishing")
    modes.add_argument("--check", action="store_true", help="only check committed packs and loader")
    args = parser.parse_args()
    if args.check:
        verify(WEB)
        return
    with tempfile.TemporaryDirectory(dir=WEB) as temp:
        folder = Path(temp)
        full = folder / "full.pck"
        subprocess.run([os.environ.get("GODOT", "godot"), "--headless", "--path", str(ROOT),
                        "--export-pack", "Web", str(full)], check=True)
        if args.check_export:
            _, entries = read_pack(full)
            check_export(verify(WEB), {name: export_identity(name, item) for name, item in entries.items()})
            print(f"Web release is current ({len(entries)} resources)")
            return
        split(full, folder)
        # Never publish part of a failed export. Update the HTML last.
        for name in (*PACKS, "index.html"):
            (folder / name).replace(WEB / name)


if __name__ == "__main__":
    main()
