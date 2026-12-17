"""Run every data builder in the order they depend on each other.

    python3 tools/scenarios/rebuild_all.py            # regenerate data/
    python3 tools/scenarios/rebuild_all.py --check    # verify in a temporary copy

The training exercises copy Northern Passage's chart, the operation pass
re-encodes each mission, and the recognition brief reads the new platform
files. Keep that sequence in both modes. Needs shapely and pyshp.
"""
import argparse
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
SEQUENCE = ["build_scenarios.py", "build_northern_passage.py", "build_cold_war.py", "build_theatres.py",
            "build_pacific_lifeline.py", "build_arctic_service.py", "operation_design.py", "build_command_training.py"]


def rebuild(here):
    for name in SEQUENCE:
        print("== " + name, flush=True)
        subprocess.run([sys.executable, str(here / name)], cwd=here, check=True)


def files(root):
    return {path.relative_to(root) for path in root.rglob("*") if path.is_file()}


def check(root):
    """Compare the actual files before Git can mask a reverted local edit.

    Builders resolve their output paths relative to their own scripts. Copy
    inputs and scripts together so even an interrupted write stays private.
    """
    data = root / "data"
    with tempfile.TemporaryDirectory(prefix="naval-scenarios-") as tmp:
        copy = Path(tmp) / "data"
        scripts = Path(tmp) / "tools" / "scenarios"
        shutil.copytree(data, copy)
        shutil.copytree(root / "tools" / "scenarios", scripts,
                        ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        rebuild(scripts)
        current, generated = files(data), files(copy)
        changed = current ^ generated
        for path in current & generated:
            if (data / path).read_bytes() != (copy / path).read_bytes():
                changed.add(path)
        return sorted(changed)


def main():
    parser = argparse.ArgumentParser(description="Rebuild the scenario and platform data.")
    parser.add_argument("--check", action="store_true", help="check the data without replacing any files")
    if not parser.parse_args().check:
        rebuild(HERE)
        return 0
    changed = check(ROOT)
    if changed:
        print("Differences from a fresh build:")
        for path in changed:
            print("  data/" + path.as_posix())
        return 1
    # Keep the existing clean-tree check, including untracked files.
    status = subprocess.run(["git", "status", "--porcelain", "--", "data"], cwd=ROOT,
                            capture_output=True, text=True, check=True).stdout
    if status:
        print("Local changes under data/:\n" + status)
        return 1
    print("data/ is exactly what the builders write.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
