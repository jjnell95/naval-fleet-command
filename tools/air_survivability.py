#!/usr/bin/env python3
"""The aircraft survivability bench: fixed duels and scenario samples over seeds, tabulated.

Usage:
  python3 tools/air_survivability.py GODOT [--seeds=16] [--scenario-seeds=4] [--only=transit,helo]
                                           [--jobs=N] [--out=FILE.jsonl] [--root=DIR] [--no-check]

Each case is flown by tools/air_survivability.gd (see tools/air_survivability_run.gd for what a
case is): a duel over `--seeds` seeds, a scenario sample over `--scenario-seeds`. Every guided
round fired at an aircraft is logged, and every aircraft's fate. The first table gives, per case:
aircraft fired on, hit and lost, the subject aircraft lost (the aircraft the case is about, where
it has one), the median time from the first launch at an aircraft to its loss, the share of
rounds that arrived with the target flying a defence, and how the rounds ended. The second gives
the chance at the roll by weapon family and target kind, split by whether the target was
defending. BASELINE holds the same figures at the commit before aircraft were given a hit model
and a defence of their own (68d6488), from the two audits and from this bench run against that
tree; it is printed beside the new figures.

The run fails (exit 1) when a case is outside its THRESHOLDS, so it can be used as a regression
check. Not part of CI: the duels take about two minutes on four cores, the scenario samples
another ten. `--root` flies another checkout with this bench's own two scripts copied into it
(used once, for the baseline). A threshold needs the seeds to mean anything: with fewer than 16
for a duel the check is reported but does not fail the run.
"""
import json
import statistics
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TIMEOUT_S = 3600
SEEDS_PER_PROCESS = 4

# case -> (kind, what it is)
CASES = {
    'transit': ('duel', 'fighter on a plain MOVE across a 25 nm missile frigate'),
    'turn_away': ('duel', 'fighter closing a 108 nm destroyer, ordered home when first fired on'),
    'standoff': ('duel', 'fighter in to 60 nm of the 108 nm destroyer and home again, no order'),
    'helo': ('duel', 'helicopter working a box 15 nm from the frigate for half an hour'),
    'helo_leave': ('duel', 'the same helicopter, ordered out when first fired on'),
    'bvr': ('duel', '2 v 2 beyond visual range, F/A-18E against Su-35S, AI both sides'),
    'bvr_mirror': ('duel', '2 v 2 beyond visual range, F/A-18E both sides, AI both sides'),
    'large': ('duel', 'patrol aircraft flown straight across the 108 nm destroyer'),
    'large_edge': ('duel', 'patrol aircraft passing 15 nm from a 40 nm frigate'),
    'raid': ('duel', 'surface group missile raid on two escorts (no aircraft)'),
    'airraid': ('duel', 'AI strike of four on two escorts'),
    'aegis_bastion': ('scenario', 'Aegis Bastion to 5,400 s, AI both sides'),
    'taiwan_strait': ('scenario', 'Taiwan Strait to 5,400 s, AI both sides'),
    'tartus': ('scenario', 'Tartus to 5,400 s, AI both sides'),
}

# case -> list of (metric, low, high): the share must lie within the band. Metrics: `subject_lost`
# (share of the subject aircraft lost), `lost_of_all` (share of every aircraft in the case lost),
# `blue_lost` / `red_lost` (at least one loss a side, as a share of trials), `asm_hit` (share of
# anti-ship rounds that hit).
THRESHOLDS = {
    'transit': [('subject_lost', 0.10, 0.50)],
    'turn_away': [('subject_lost', 0.0, 0.25)],
    'helo': [('subject_lost', 0.15, 0.65)],
    'bvr': [('lost_of_all', 0.10, 0.55), ('blue_lost', 0.2, 1.0), ('red_lost', 0.2, 1.0)],
    'bvr_mirror': [('lost_of_all', 0.10, 0.55), ('blue_lost', 0.2, 1.0), ('red_lost', 0.2, 1.0)],
    'large': [('subject_lost', 0.60, 1.0)],
    'airraid': [('lost_of_all', 0.25, 0.9)],
}

# The same figures at 68d6488: (subject or all aircraft lost, of how many, source).
BASELINE = {
    'transit': (29, 32, 'air-empirical 4.3'),
    'standoff': (26, 30, 'air-codepath, standoff'),
    'helo': (32, 32, 'air-empirical 4.3'),
    'bvr': (15, 32, 'air-empirical 4.3'),
    'large_edge': (7, 8, 'air-empirical 4.3'),
    'airraid': (24, 32, 'air-empirical 4.3'),
}


def chunks(first, last, size):
    while first <= last:
        yield first, min(first + size - 1, last)
        first += size


def fly(godot, root, case, first, last):
    cmd = [godot, '--headless', '--path', str(root), '--script', 'tools/air_survivability.gd', '--',
           '--case=' + case, '--seeds=%d-%d' % (first, last)]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=TIMEOUT_S).stdout
    except subprocess.TimeoutExpired:
        return [dict(case=case, seed=first, error='TIMEOUT')]
    trials = [json.loads(line[len('[air] '):]) for line in out.splitlines() if line.startswith('[air] {')]
    return trials or [dict(case=case, seed=first, error='no result', tail=out.splitlines()[-5:])]


def share(part, whole):
    return part / whole if whole else 0.0


def pct(part, whole):
    return '-' if not whole else '%d%%' % round(100.0 * part / whole)


def summarise(case, trials):
    """One case's figures from its trials."""
    s = dict(case=case, trials=0, errors=0, aircraft=0, fired_on=0, hit=0, lost=0, subjects=0, subjects_lost=0,
             times=[], rounds=0, impacts=0, defended=0, ends={}, blue_trials_lost=0, red_trials_lost=0,
             asm=dict(fired=0, hit=0, intercepted=0, decoyed=0, miss=0, other=0), ships_lost=0, ships_damaged=0,
             states={1: 0, 2: 0}, pk=[])
    for t in trials:
        if 'error' in t:
            s['errors'] += 1
            continue
        s['trials'] += 1
        sides = set()
        for a in t['aircraft']:
            s['aircraft'] += 1
            if a['rounds_at'] > 0:
                s['fired_on'] += 1
            if a['hits'] > 0:
                s['hit'] += 1
            if a['lost']:
                s['lost'] += 1
                sides.add(a['faction'])
                if a['first_shot_s'] >= 0:
                    s['times'].append(a['lost_s'] - a['first_shot_s'])
            elif a['state'] in s['states']:
                s['states'][a['state']] += 1
            if a.get('subject') and a['rounds_at'] > 0:
                s['subjects'] += 1
                s['subjects_lost'] += 1 if a['lost'] else 0
        s['blue_trials_lost'] += 1 if 'BLUE' in sides else 0
        s['red_trials_lost'] += 1 if 'RED' in sides else 0
        for r in t['rounds']:
            s['rounds'] += 1
            s['ends'][r['reason']] = s['ends'].get(r['reason'], 0) + 1
            if r['impact']:
                s['impacts'] += 1
                s['defended'] += 1 if r['defending'] else 0
            if r['pk'] >= 0:
                s['pk'].append((r['family'], r['class'], bool(r['defending']), r['pk'], r['flown_share']))
        for side in t.get('asm', {}).values():
            for key in s['asm']:
                s['asm'][key] += side.get(key, 0)
        blue = t.get('ships', {}).get('BLUE', {})
        s['ships_lost'] += blue.get('lost', 0)
        s['ships_damaged'] += blue.get('damaged', 0)
    return s


def metric(s, name):
    if name == 'subject_lost':
        return share(s['subjects_lost'], s['subjects'])
    if name == 'lost_of_all':
        return share(s['lost'], s['aircraft'])
    if name == 'blue_lost':
        return share(s['blue_trials_lost'], s['trials'])
    if name == 'red_lost':
        return share(s['red_trials_lost'], s['trials'])
    if name == 'asm_hit':
        return share(s['asm']['hit'], s['asm']['fired'])
    raise KeyError(name)


def ends_text(ends):
    order = ['HIT', 'MISS', 'SAME PASS', 'DECOYED', 'RANGE EXHAUSTED', 'GUIDANCE LOST', 'NO ACQUISITION', 'TARGET LOST']
    keys = [k for k in order if k in ends] + sorted(k for k in ends if k not in order)
    return ', '.join('%s %d' % (k.lower(), ends[k]) for k in keys)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    godot = sys.argv[1]
    opts = dict(a[2:].split('=', 1) for a in sys.argv[2:] if a.startswith('--') and '=' in a)
    flags = {a for a in sys.argv[2:] if a.startswith('--') and '=' not in a}
    seeds = int(opts.get('seeds', '16'))
    scenario_seeds = int(opts.get('scenario-seeds', '4'))
    only = opts['only'].split(',') if 'only' in opts else list(CASES)
    root = Path(opts['root']).resolve() if 'root' in opts else ROOT
    if root != ROOT:
        for name in ('air_survivability.gd', 'air_survivability_run.gd'):
            (root / 'tools' / name).write_text((ROOT / 'tools' / name).read_text())
    jobs = []
    for case in only:
        count = scenario_seeds if CASES[case][0] == 'scenario' else seeds
        per = 1 if CASES[case][0] == 'scenario' else SEEDS_PER_PROCESS
        jobs += [(case, a, b) for a, b in chunks(1, count, per)]
    with ThreadPoolExecutor(max_workers=int(opts.get('jobs', '3'))) as pool:
        results = list(pool.map(lambda j: fly(godot, root, *j), jobs))
    trials = [t for chunk in results for t in chunk]
    if 'out' in opts:
        Path(opts['out']).write_text(''.join(json.dumps(t, ensure_ascii=False) + '\n' for t in trials))
    summaries = {case: summarise(case, [t for t in trials if t['case'] == case]) for case in only}

    print('| Case | Trials | Aircraft fired on | Hit | Lost | Subject lost | Before (68d6488) | Median s, first launch to loss '
          '| Left damaged / mission kill | Rounds | Impacts with a defence in force | How the rounds ended |')
    print('|---|---|---|---|---|---|---|---|---|---|---|---|')
    for case in only:
        s = summaries[case]
        before = BASELINE.get(case)
        print('| %s: %s | %d%s | %d | %d | %d (%s) | %s | %s | %s | %d / %d | %d | %s | %s |' % (
            case, CASES[case][1], s['trials'], ' (%d failed)' % s['errors'] if s['errors'] else '', s['fired_on'], s['hit'],
            s['lost'], pct(s['lost'], s['fired_on']),
            '%d of %d (%s)' % (s['subjects_lost'], s['subjects'], pct(s['subjects_lost'], s['subjects'])) if s['subjects'] else '-',
            '%d of %d (%s), %s' % (before[0], before[1], pct(before[0], before[1]), before[2]) if before else '-',
            '%d' % round(statistics.median(s['times'])) if s['times'] else '-',
            s['states'][1], s['states'][2], s['rounds'], pct(s['defended'], s['impacts']), ends_text(s['ends'])))

    print()
    print('| Weapon family | Target | Defending | Rounds at the roll | Mean chance | Lowest | Highest | Mean chance, last fifth of reach |')
    print('|---|---|---|---|---|---|---|---|')
    groups = {}
    for s in summaries.values():
        for fam, kind, defending, pk, flown in s['pk']:
            groups.setdefault((fam, kind, defending), []).append((pk, flown))
    for key in sorted(groups):
        rows = groups[key]
        late = [pk for pk, flown in rows if flown >= 0.8]
        print('| %s | %s | %s | %d | %.2f | %.2f | %.2f | %s |' % (
            key[0], key[1], 'yes' if key[2] else 'no', len(rows), statistics.mean(pk for pk, _ in rows),
            min(pk for pk, _ in rows), max(pk for pk, _ in rows), '%.2f (%d)' % (statistics.mean(late), len(late)) if late else '-'))

    raids = [(case, s) for case, s in summaries.items() if s['asm']['fired']]
    if raids:
        print()
        print('| Case | Anti-ship rounds fired | Hit | Intercepted | Decoyed | Missed | Other | Player ships lost | Player ships damaged |')
        print('|---|---|---|---|---|---|---|---|---|')
        for case, s in raids:
            a = s['asm']
            print('| %s | %d | %d | %d | %d | %d | %d | %d | %d |' % (
                case, a['fired'], a['hit'], a['intercepted'], a['decoyed'], a['miss'], a['other'], s['ships_lost'], s['ships_damaged']))

    print()
    failed = 0
    for case in only:
        for name, low, high in THRESHOLDS.get(case, []):
            s = summaries[case]
            value = metric(s, name)
            ok = low <= value <= high and not s['errors']
            enough = s['trials'] >= 16
            print('%s  %s %s = %.2f, wanted %.2f to %.2f%s' % (
                'PASS' if ok else ('FAIL' if enough else 'low n'), case, name, value, low, high, '' if enough else ' (fewer than 16 trials)'))
            if not ok and enough and '--no-check' not in flags:
                failed += 1
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
