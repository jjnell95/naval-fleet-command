"""The sentence the after-action report puts under VICTORY.

`objectives.text` is the tasking: it tells the commander what to do. Once the mission is won the
report says what was done instead. The sentence has to be true of every way the operation can be
won, so it keeps to the tasks and never claims a sinking.
"""

VICTORY = {
    'aegis_bastion': 'The four-hour watch is complete, the protected ships are afloat and at least one aircraft was recovered.',
    'arctic_01_ice_edge': 'All four people are safe ashore, Storis has her crate and has checked in at Ice Station.',
    'arctic_02_soundings': 'Both samples are sealed, Atlantis is at Recovery and all four people are safe ashore.',
    'carrier_qualification': 'One landing aboard ship and one at an airfield: the crews are qualified.',
    'cold_war_01_convoy': 'MV North Star reached her handover box and was held there safely.',
    'cold_war_02_barrier': 'The barrier held.',
    'cold_war_03_carrier': 'The carrier watch is complete, the protected ships are afloat and at least one aircraft was recovered.',
    'gulf_01_hormuz': 'At least two tankers are through the strait and safe in the handover area.',
    'gulf_02_fujairah': 'Both tankers are safe in the Fujairah anchorage.',
    'lifeline_01_marianas': 'Saipan has its nine crates and Ohio has checked in at Relay Gate.',
    'lifeline_02_crossdeck': 'Both ships have their supplies, Spearhead made North Roads and Seawolf checked in at Sound Gate.',
    'lifeline_03_squall': 'Eighteen people are safe ashore and Mercy made South Roads.',
    'med_01_tartus': 'Mistral reached her holding box and was held there safely.',
    'northern_passage': 'Northern Light reached the exit box in time.',
    'pacific_02_taiwan_strait': 'The five-hour watch is complete, the protected ships are afloat and at least one aircraft was recovered.',
    'training_asw': 'The sonar drill is complete: listened, localized, attacked on a measured fix and recovered the array.',
    'training_beacon': 'The signal is answered and the rescue is complete.',
    'training_missile_defence': 'The inbound was engaged on your order and USS Practice is afloat.',
}


def apply(scenario):
    text = VICTORY.get(scenario['id'])
    if text:
        scenario['objectives']['victory_text'] = text
    return scenario
