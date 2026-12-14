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
import re
import subprocess
import time
from pathlib import Path

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('godot')
parser.add_argument('results', type=Path)
parser.add_argument('--through-watch', action='store_true')
parser.add_argument('--only', help='comma-separated scenario IDs')
args = parser.parse_args()
out = args.results.resolve()
out.mkdir(parents=True, exist_ok=True)
RUN_TIMEOUT_S = 900  # a hang ceiling; the largest mission takes ~520 s on a slow container
scenarios = {p.stem: p for p in (root / 'data/scenarios').glob('*.json')}
limit = 6000
if args.through_watch:
    campaigns = json.loads((root / 'data/campaigns.json').read_text())['campaigns']
    scenarios = {op: scenarios[op] for c in campaigns for op in c['operations']}
    limit = 12 * 3600
    RUN_TIMEOUT_S = 5400
if args.only:
    selected = set(args.only.split(','))
    if selected - scenarios.keys():
        parser.error('Unknown scenario for this sweep: ' + ', '.join(sorted(selected - scenarios.keys())))
    scenarios = {key: scenarios[key] for key in selected}
if not scenarios:
    parser.error('No scenarios to check')
results = []
for seed in (2, 13):
    for scenario in sorted(scenarios.values()):
        command = [args.godot, '--headless', '--path', str(root), '--',
                   '--autopilot', f'--seed={seed}', f'--fastforward={limit}',
                   f'--scenario=res://data/scenarios/{scenario.name}', '--dump']
        if args.through_watch:
            command.append('--stop-at-result')
        started = time.monotonic()
        try:
            run = subprocess.run(command, capture_output=True, text=True, timeout=RUN_TIMEOUT_S)
        except subprocess.TimeoutExpired:
            print(json.dumps(dict(scenario=scenario.stem, seed=seed, ok=False,
                                  error="timed out after %d s" % RUN_TIMEOUT_S)), flush=True)
            results.append(dict(scenario=scenario.stem, seed=seed, ok=False, seconds=0,
                                result=None, aground=0, wall_s=RUN_TIMEOUT_S))
            continue
        wall = round(time.monotonic() - started, 1)
        log = run.stdout + run.stderr
        (out / f'{scenario.stem}-{seed}.log').write_text(log)
        final = re.search(r'weapons in flight=(\d+)  mission=(\d+)  sim_time=([\d.]+)', log)
        grounded = re.search(r'terrain: \d+ landmasses, (\d+) aground', log)
        ok = (run.returncode == 0 and final is not None
              and (not args.through_watch or int(final[2]) in (1, 2))
              and 'SCRIPT ERROR' not in log and 'Parse Error' not in log
              and 'has no home' not in log
              and (grounded is None or int(grounded[1]) == 0))
        row = dict(scenario=scenario.stem, seed=seed, ok=ok,
                   seconds=float(final[3]) if final else 0,
                   result=int(final[2]) if final else None,
                   aground=int(grounded[1]) if grounded else 0,
                   wall_s=wall)
        results.append(row)
        print(json.dumps(row), flush=True)
(out / 'results.json').write_text(json.dumps(results, indent=2) + '\n')
raise SystemExit(0 if all(r['ok'] for r in results) else 1)
