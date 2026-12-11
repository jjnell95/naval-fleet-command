"""Authored recognition intelligence for the fictional shipped operations.

This catalogue library never queries spawned units or hidden positions. A match still requires
sensor evidence. National origin alone is not hostile intent outside these briefed wars.
Civil shipping has no blanket affiliation assertion: reports must establish its identity.
"""
from pathlib import Path
import json
import re

ROOT = Path(__file__).resolve().parents[2]
# The nation tables live in one file that the catalogue checker reads too (tools/catalogue).
NATIONS = json.loads((Path(__file__).resolve().parent / "recognition_nations.json").read_text())
ALLIED = set(NATIONS["allied"])
OPPOSITION = {sid: set(nations) for sid, nations in NATIONS["opposition"].items()}
UNALIGNED = set(NATIONS["unaligned"])
KNOWN = ALLIED | UNALIGNED | set().union(*OPPOSITION.values())


def apply_recognition_brief(scenario):
    opponents = OPPOSITION.get(scenario["id"])
    if opponents is None:
        return scenario
    blue, red = {}, {}
    for path in sorted((ROOT / "data/platforms").rglob("*.tres")):
        text = path.read_text()
        ident = re.search(r'^id = "([^"]+)"', text, re.M)
        nation = re.search(r'^nation = "([^"]+)"', text, re.M)
        if not ident or not nation:
            continue
        key, country = ident[1], nation[1]
        if country not in KNOWN:
            # A nation nobody placed used to get no affiliation at all, silently.
            raise SystemExit("%s: nation %r is not in tools/scenarios/recognition_nations.json; add it to "
                             "allied, to an operation's opposition, or to unaligned" % (key, country))
        if re.search(r'^category = "hospital ship"$', text, re.M):
            # Both sides recognize the marked medical ship as a relief vessel.
            blue[key], red[key] = "NEUTRAL", "NEUTRAL"
        elif country in opponents:
            blue[key], red[key] = "HOSTILE", "FRIENDLY"
        elif country in ALLIED:
            blue[key], red[key] = "FRIENDLY", "HOSTILE"
    scenario["recognition_affiliations"] = {"BLUE": blue, "RED": red}
    scenario["recognition_note"] = (
        "In this fictional operation, the brief declares recognized opposing military families "
        "hostile. Sensor-library evidence is required; an unidentified radar return is not hostile. "
        "The brief contains no positions, exact callsigns, or guarantee that a listed type is present."
    )
    return scenario
