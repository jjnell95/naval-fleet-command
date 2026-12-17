"""Exercise the real game entrypoint, AI, and scenario lifecycle with deterministic seeds.
Usage: python3 tools/smoke_scenarios.py GODOT RESULTS [--through-watch] [--only=id,id]

The default samples all missions at 6,000 seconds and does not judge their outcome.
--through-watch runs the campaign operations to a result, up to twelve simulated
hours, and fails a run still open at that point. A defeat is a resolved game.

The per-run timeout is generous because the large scenarios are large: a two-carrier task force
with both air wings up is around eighty actors, and 6,000 simulated seconds of that takes a few
minutes of wall clock on a modest machine. A run that hits the cap is reported as a failure, so
this is a ceiling to notice a hang, not a performance budget.
"""
import argparse
import json
import subprocess
import time
from pathlib import Path

from replay_run import engine_error

ROOT = Path(__file__).resolve().parents[1]
REPORT = "[Dev] scenario result "
SAMPLE_S = 6000
WATCH_S = 12 * 3600


def read_report(log, scenario, seed, through_watch):
    """Accept only the requested engagement, at a valid fixed step, with its terrain."""
    lines = log.splitlines()
    error = engine_error(lines)
    if error:
        raise ValueError(error)
    if "has no home" in log:
        raise ValueError("aircraft has no home")
    reports = [line[len(REPORT):] for line in lines if line.startswith(REPORT)]
    if len(reports) != 1:
        raise ValueError(f"expected one scenario result, got {len(reports)}")
    data = json.loads(reports[0])
    if not isinstance(data, dict):
        raise ValueError("invalid scenario result")
    land = json.loads(scenario.read_text(encoding="utf-8")).get("terrain", {}).get("land", [])
    expected = {"scenario": scenario.stem, "seed": seed, "autopilot": True, "landmasses": len(land)}
    for field, value in expected.items():
        if type(data.get(field)) is not type(value) or data[field] != value:
            raise ValueError(f"expected {field}={value!r}, got {data.get(field)!r}")
    if type(data.get("aground")) is not int or data["aground"] < 0:
        raise ValueError("missing or invalid grounding count")
    if type(data.get("result")) is not int or data["result"] not in (0, 1, 2):
        raise ValueError("invalid mission result")
    seconds = data.get("seconds")
    if type(seconds) not in (float, int) or not 0 < seconds <= WATCH_S or seconds % 0.25:
        raise ValueError(f"invalid simulation time {seconds!r}")
    if not through_watch and seconds != SAMPLE_S:
        raise ValueError(f"expected {SAMPLE_S} simulated seconds, got {seconds}")
    return data


def run_case(godot, out, scenario, seed, through_watch):
    limit = WATCH_S if through_watch else SAMPLE_S
    timeout = 5400 if through_watch else 900
    command = [godot, "--headless", "--path", str(ROOT), "--", "--autopilot",
               f"--seed={seed}", f"--fastforward={limit}",
               f"--scenario=res://data/scenarios/{scenario.name}", "--dump"]
    if through_watch:
        command.append("--stop-at-result")
    path = out / f"{scenario.stem}-{seed}.log"
    row = dict(scenario=scenario.stem, seed=seed, ok=False, seconds=0, result=None, aground=None)
    started = time.monotonic()
    try:
        # Truncate the old log before launch. Keep this run's partial output on timeout.
        with path.open("w", encoding="utf-8") as stream:
            run = subprocess.run(command, stdout=stream, stderr=subprocess.STDOUT, timeout=timeout)
        if run.returncode:
            raise ValueError(f"engine exited with code {run.returncode}")
        data = read_report(path.read_text(encoding="utf-8", errors="replace"), scenario, seed, through_watch)
        row.update(seconds=data["seconds"], result=data["result"], aground=data["aground"])
        if data["aground"]:
            raise ValueError(f'{data["aground"]} aground')
        if through_watch and data["result"] == 0:
            raise ValueError("operation still running")
        row["ok"] = True
    except subprocess.TimeoutExpired:
        row["error"] = f"timed out after {timeout} s"
    except (ValueError, OSError) as exc:
        row["error"] = str(exc)
    row["wall_s"] = round(time.monotonic() - started, 1)
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot")
    parser.add_argument("results", type=Path)
    parser.add_argument("--through-watch", action="store_true")
    parser.add_argument("--only", help="comma-separated scenario IDs")
    args = parser.parse_args()
    scenarios = {p.stem: p for p in (ROOT / "data/scenarios").glob("*.json")}
    if args.through_watch:
        campaigns = json.loads((ROOT / "data/campaigns.json").read_text(encoding="utf-8"))["campaigns"]
        scenarios = {op: scenarios[op] for c in campaigns for op in c["operations"]}
    if args.only is not None:
        selected = {name.strip() for name in args.only.split(",")}
        if "" in selected:
            parser.error("Expected a scenario ID after --only")
        if selected - scenarios.keys():
            parser.error("Unknown scenario for this sweep: " + ", ".join(sorted(selected - scenarios.keys())))
        scenarios = {key: scenarios[key] for key in selected}
    if not scenarios:
        parser.error("No scenarios to check")

    out = args.results.resolve()
    out.mkdir(parents=True, exist_ok=True)
    results = []
    for seed in (2, 13):
        for scenario in sorted(scenarios.values()):
            row = run_case(args.godot, out, scenario, seed, args.through_watch)
            results.append(row)
            print(json.dumps(row), flush=True)
    (out / "results.json").write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
    return 0 if all(r["ok"] for r in results) else 1


if __name__ == "__main__":
    raise SystemExit(main())
