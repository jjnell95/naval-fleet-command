"""Authored operation structure applied by every scenario builder. Idempotent on shipped JSON.

All scheduling, air readiness and magazine budgets are fictional game design, not real plans.
Theatre identity and geometry remain owned by the original geographic scenario builders.

Each operation's events are reactive (scripts/simulation/operation_director.gd reads them): they
fire on the battle itself, such as a convoy passing a point, what a side's own plot holds, a base's
readiness, a ship hit or radiating, and some of their timing and shape is drawn once per engagement
from a seeded stream (a window, a chance, one of several variants). Contact reports are wide datums
on the plot, never firing solutions, and a tasking change always arrives with an order that says
what changed. The opposing side's decisions are never announced, except through a report a
player's own intelligence could plausibly make.

M35's opening hold (a 15 nm, five-minute station gate on one ship before any task could start) is
gone. Nothing could fail it by movement, so it was a fixed five-minute delay presented as a
decision, and losing the station ship in those five minutes locked every task. The destination
holds (`*_handover`) stay: holding the box is the delivery.
"""
from copy import deepcopy
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# Bumped when the pass changes. A file already at or past it is left alone, so running this module
# on its own only re-encodes the shipped files; regenerate through the five builders.
REVISION = 30
LIFELINE = {'lifeline_01_marianas', 'lifeline_02_crossdeck', 'lifeline_03_squall', 'arctic_01_ice_edge', 'arctic_02_soundings'}
# Each operation has a distinct command problem: one 2027 operation per chart region and three
# 1990 operations. M35 cut the overlapping missions; the two exercises stay on the Training shelf.
PLANS = {
 'cold_war_01_convoy': [('Form the escort', 'Decide where the frigates go: both close around North Star, or Elrod and its Seahawk ahead to find the corvette while Nicholas stays with the cargo.'), ('Clear the approaches', 'Classify every surface contact before firing. Coastal radar reports arrive as wide datums, not solutions, and not every contact on this route is hostile. Keep the shared Mk 13 magazines for missile defence.'), ('Deliver the convoy', 'Escort North Star into the handover box, then hold her there for five minutes. Watch for a change of box.')],
 'cold_war_02_barrier': [('Set the barrier', 'Put Dallas and the helicopters across the likely lanes. A loud Spruance can turn the boat from a transit into an attack.'), ('Localize the submarine', 'Fixed-array cues arrive as wide datums. Use passive bearings and spaced sonobuoys; a bearing or a cue is not a torpedo solution.'), ('Deny the passage', 'Stop the Victor III or maintain the barrier until the watch ends; a breakout still means defeat, and there may be more than one boat.')],
 'cold_war_03_carrier': [('Build the air picture', 'Get the Hawkeye and a Tomcat section up toward the threat axis. The raids keep no timetable: a second element follows once the enemy holds the group, or when it is provoked.'), ('Fight the raids or strike the cruiser', 'The four Intruders can put Harpoons into Slava from outside her SA-N-6 once she is located and classified. Alert, she shoots down most of a small salvo, so strike with all four; a hit brings the next raid at once, and every catapult and recovery slot the strike uses is one the Tomcats cannot.'), ('Recover and reset', 'Complete the two-hour watch and recover at least one aircraft. A carrier or cruiser loss still ends the operation.')],
 'pacific_02_taiwan_strait': [('Establish the picket', 'Put Hawkeye, CAP and the electronic-attack section up early; the KJ-500 holding the carrier is what brings the next raid and the next fighters.'), ('Meet the follow-on strike', 'Bomber elements arrive in separate waves and not always on the same axis. Protect the eastern pickets while the carrier cycles its larger air wing.'), ('Recover the air plan', 'Complete the five-hour watch and recover at least one aircraft. A surface kill alone does not cancel the air threat.')],
 'gulf_02_fujairah': [('Search a lane', 'Pick the water to open and put the hunters on it. The danger area is much larger than any one field, and each side of the anchorage may hold something different.'), ('Clear it, and guard the clearers', 'Neutralise what is found and go over the ground again. Canberra and Puller are unarmed; expect company from the north once the work is seen.'), ('Bring the tankers in', 'Bring both tankers through the lane slowly and keep them inside the anchorage for five minutes before the deadline.')],
 'gulf_01_hormuz': [('Assemble the convoy', 'The tankers are in the lane on their route and the escorts are formed on Gulf Horizon; adjust the screen before the shore batteries come out. Classify small craft before firing; UKMTO and coastal reports are datums, not solutions.'), ('Clear the strait', 'Escort at least two tankers through the mixed coastal, submarine and small-craft threat. The convoy passing Larak can bring out a second swarm, ahead or astern. Reserve short-range interceptors for leakers.'), ('Handover in the Gulf of Oman', 'Keep two tankers inside the destination box for five minutes; the transit deadline remains in force.')],
 'med_01_tartus': [('Cover the amphibious group', 'Get AEW and fighter cover up and keep Mistral behind the screen. Her progress east is what Khmeimim is watching.'), ('Cross the threat axis', 'Strike aircraft come in separate elements and not always from the same side of Cyprus. If the Bastion battery shows itself, the holding box can move.'), ('Secure the holding area', 'Keep Mistral in the holding box for five minutes after arrival. Civilian losses remain unacceptable.')],
 'aegis_bastion': [('Build the picket', 'Put Jack H. Lucas and Gettysburg between the group and the Kola and get airborne warning up. Keep the carrier and Maud farther back.'), ('Defend the force', 'Ballistic and low-altitude threats require different interceptors. The second Kinzhal element comes when Monchegorsk is ready, sooner if its ships are hit or its picture finds the carrier.'), ('Reset for another strike', 'Complete the four-hour watch and recover an aircraft. Launch reserve sections as the ready deck empties.')],
}
RECOVER = {'cold_war_03_carrier', 'pacific_02_taiwan_strait', 'aegis_bastion'}
# Later shore elements whose readiness an event decides. The authored time is only the fallback,
# beyond the latest moment the event can fire (Tartus: 10800 s plus its 300 s), so it never
# pre-empts the decision.
EVENT_READINESS = {
 'aegis_bastion': ('mig31k', 'su35s'),
 'pacific_02_taiwan_strait': ('j16',),
 'med_01_tartus': ('su34', 'su35s'),
}
READINESS_FALLBACK_S = 12600
# Hormuz's shore batteries, which leave the opening force and come out of their hides by event.
HORMUZ_BATTERIES = ('Qeshm coastal battery', 'Bandar Abbas ballistic battery')
# The drones that spot for the ballistic battery, and the theatre builder's first order about them.
DRONES = ['Mohajer 81', 'Mohajer 82']
DRONE_ORDER = 'Killing the drones early is cheaper than stopping the missiles late.'


def _modern_wing(host):
    """59-aircraft fictional US wing: 36 fighters, 5 EW, 4 AEW, 8 ASW, 6 utility.
    Sections, readiness and weapons are game estimates; no actual deployment is asserted.
    """
    wing = host.get('air_wing', [])
    fighters = [e for e in wing if e['platform'].startswith('usn_fighter_')]
    if not fighters:
        return
    out = []
    for e in wing:
        p = e['platform']
        e = deepcopy(e)
        if p.startswith('usn_fighter_'):
            e['count'] = 36 // len(fighters)
        else:
            e['count'] = {'usn_ea_ea18g': 5, 'usn_aew_e2d': 4, 'usn_helo_mh60r': 8, 'usn_helo_mh60s': 6}.get(p, e['count'])
        # The ready deck is deliberately limited. The rest still exist aboard and are lost
        # with the host, and they consume ordinary launch spots when their preparation ends.
        ready = deepcopy(e)
        ready['count'] = min(e['count'], 4 if 'fighter' in p else 2 if 'helo' in p else 1)
        reserve = deepcopy(e)
        reserve['count'] = e['count'] - ready['count']
        reserve['first_modex'] = e.get('first_modex', 1) + ready['count']
        reserve['ready_after_s'] = 1800 if 'fighter' in p else 1200
        if p in ('usn_fighter_fa18e', 'usn_fighter_fa18f'):
            ready['loadout'] = {'aim120_family': 6 if p.endswith('fa18e') else 2, 'aim9x_air': 2}
            reserve['loadout'] = {'aim120_family': 2, 'aim9x_air': 2, 'agm_158c_lrasm': 2}
            ready['squadron'] = e.get('squadron', 'Scenario section') + ' / CAP'
            reserve['squadron'] = e.get('squadron', 'Scenario section') + ' / maritime strike'
        out.append(ready)
        if reserve['count']:
            out.append(reserve)
    host['air_wing'] = out


def unique_wing_callsigns(d):
    names = {u['callsign'] for u in d['units']}
    for host in d['units']:
        for entry in host.get('air_wing', []):
            base = entry.get('callsign', entry.get('squadron', ''))
            if not base:
                continue
            first = entry.get('first_modex', 1)
            calls = [f'{base} {first+i}' for i in range(entry['count'])]
            if any(c in names for c in calls):
                base += ' ' + host['callsign'].split()[0]
                entry['callsign'] = base
                calls = [f'{base} {first+i}' for i in range(entry['count'])]
            names.update(calls)


# --- Event vocabulary -------------------------------------------------------------------------
# Small constructors for scripts/simulation/operation_director.gd's schema. Positions are nm
# about the chart anchor, as everywhere else in a scenario.

def reach(callsigns, center, radius, count=1):
    return dict(type='reach_area', callsigns=list(callsigns), center_nm=list(center), radius_nm=radius, count=count)


def held(faction, callsigns, at_least='UNKNOWN', **extra):
    """Whether `faction`'s own plot holds the named units, classified at least this far."""
    return dict(type='track_held', faction=faction, callsigns=list(callsigns), min_classification=at_least, **extra)


def damaged(callsigns, below=0.95):
    return dict(type='unit_damaged', callsigns=list(callsigns), health_below=below)


def lost(callsigns):
    return dict(type='all_units_lost', callsigns=list(callsigns))


def any_of(*conditions):
    return dict(type='any', of=list(conditions))


def report(target, error_nm, source):
    """A contact report: a datum within `error_nm` of the target, never a firing solution."""
    return dict(target=target, error_nm=error_nm, source=source)


def bonus(oid, callsigns, text, **condition):
    """A bonus task: credited by the assessment, never needed to win. Sinking by default."""
    return dict(id=oid, type=condition.pop('type', 'all_units_lost'), callsigns=list(callsigns), optional=True, text=text, **condition)


def ready(host, platform, after_s, count=None):
    out = dict(host=host, platform=platform, ready_after_s=after_s)
    if count is not None:
        out['count'] = count
    return out


def chart_text(d, xy):
    """A position as the chart labels it (Geo.format_latlon), for an order that names a place."""
    lat0, lon0 = d['map']['anchor_lat'], d['map']['anchor_lon']
    lat = lat0 + xy[1] / 60.0
    lon = lon0 + xy[0] / (60.0 * math.cos(math.radians(lat0)))

    def fmt(value, positive, negative):
        minutes = math.floor(abs(value) * 600.0 + 0.5) / 10.0
        return '%02d°%04.1f′%s' % (int(minutes // 60), minutes % 60, positive if value >= 0 else negative)
    return '%s %s' % (fmt(lat, 'N', 'S'), fmt(lon, 'E', 'W'))


def _unit(d, callsign):
    return next(u for u in d['units'] if u['callsign'] == callsign)


def _moved(unit, position, patrol, **extra):
    """A copy of an authored unit entering from somewhere else on another route."""
    u = deepcopy(unit)
    u['position_nm'] = list(position)
    u['patrol_nm'] = [list(p) for p in patrol]
    u.update(extra)
    return u


# --- The reactions, one command problem each -----------------------------------------------------

def _convoy(d):
    cargo, corvette = 'MV North Star', 'Soviet missile corvette (Nanuchka III)'
    new_box = [4.5, 22.5]
    second = 'Soviet missile corvette 2 (Nanuchka III)'
    coaster = 'MV Bergen Coaster'
    return [
        # Where the corvette waits is the enemy's choice: across the route, by the handover box,
        # or out on the eastern flank. The escort has to find out which.
        dict(id='corvette_station', side='RED', at_s=0, variants=[
            dict(id='across_the_route', ai=[dict(units=[corvette], patrol_nm=[[0.0, -3.0], [17.4, 21.0]])]),
            dict(id='at_the_box', ai=[dict(units=[corvette], patrol_nm=[[14.0, 20.0], [6.0, 22.0], [14.0, 12.0]])]),
            dict(id='eastern_flank', ai=[dict(units=[corvette], patrol_nm=[[22.0, 6.0], [8.0, -4.0], [22.0, 6.0]])])]),
        dict(id='coastal_report', at_s_window=[600, 1500], unless=held('BLUE', [corvette], allow_stale=True),
             intel=[report(corvette, 8, 'Norwegian coastal radar')],
             message='Norwegian coastal radar reports a fast surface contact near {pos}, accuracy about 8 nm. '
                     'Identify it before you shoot: the coasters on this route are neutral.'),
        # Halfway along, a second contact closes the route. Hostile or a neutral coaster, it is
        # reported the same way; only classification tells them apart.
        dict(id='second_contact', when=reach([cargo], [1.6, 3.6], 6), latest_s=5400, variants=[
            dict(id='second_corvette', weight=2, intel=[report(second, 6, 'Norwegian coastal radar')],
                 reinforcements=[dict(platform='cw90_nanuchka', callsign=second, faction='RED', position_nm=[24.0, 26.0],
                                      heading_deg=225, speed_kn=18, patrol_nm=[[12.0, 18.0], [4.0, 10.0]])]),
            dict(id='neutral_coaster', weight=3, intel=[report(coaster, 6, 'Norwegian coastal radar')],
                 reinforcements=[dict(platform='cw90_merchant', callsign=coaster, faction='NEUTRAL', position_nm=[24.0, 26.0],
                                      heading_deg=220.4, speed_kn=12, radar_on=True, follow_route=True,
                                      patrol_nm=[[-10.0, -14.0], [-54.0, -66.0]])])],
             message='Coastal radar: a second surface contact near {pos}, accuracy about 6 nm, closing the convoy route '
                     'from the north-east. Classify it before engaging.'),
        dict(id='handover_moved', chance=0.5, when=reach([cargo], [-1.2, -0.8], 5),
             ai=[dict(units=[cargo], patrol_nm=[new_box])],
             objectives=dict(update={'handover': dict(center_nm=new_box, text='North Star reached the new handover box'),
                                     'handover_handover': dict(center_nm=new_box)}),
             message='TASKING UPDATE: the Norwegian escort group is delayed. The handover box moves about 8 nm north-west, '
                     'to %s. Steer North Star for the new box; the deadline is unchanged.' % chart_text(d, new_box)),
    ]


def _barrier(d):
    boat = 'Soviet submarine (Victor III)'
    gate = next(o for o in d['objectives']['loss'] if o['id'] == 'breakout')['center_nm']
    second = 'Soviet submarine 2 (Victor III)'
    # The builder lays the lanes out in the boat's frame and hands them over; see build_cold_war.
    lanes = d.pop('_barrier_lanes')
    start, route = lanes['second'][0], lanes['second'][1:]
    return [
        dict(id='transit_lane', side='RED', at_s=0, variants=[
            dict(id='direct', ai=[dict(units=[boat], patrol_nm=[gate])]),
            dict(id='western', ai=[dict(units=[boat], patrol_nm=lanes['western'])]),
            dict(id='eastern', ai=[dict(units=[boat], patrol_nm=lanes['eastern'])])]),
        dict(id='array_cue', at_s_window=[900, 2700], unless=held('BLUE', [boat], allow_stale=True),
             intel=[report(boat, 12, 'Fixed acoustic array')],
             message='Fixed acoustic array cue: a submerged contact near {pos}, accuracy about 12 nm. A cue is not a '
                     'firing solution; localize it with buoys or Dallas before committing a torpedo.'),
        # A commander who hears the escort may stop running and fight. Whether this one does is drawn.
        dict(id='boat_turns', side='RED', chance=0.6, when=held('RED', ['USS Spruance (DD 963)']),
             ai=[dict(units=[boat], ai_posture='standard')]),
        # Late enough to come as a surprise, early enough that a second boat left alone at its
        # quiet 7 kn still reaches the gate inside the watch.
        dict(id='second_boat', chance=0.35, at_s_window=[2400, 4800],
             reinforcements=[dict(platform='cw90_victor3', callsign=second, faction='RED', position_nm=start,
                                  heading_deg=round(_bearing(start, route[0]), 1), speed_kn=7, depth_m=160, radar_on=False,
                                  ai_posture='breakout', patrol_nm=route)],
             intel=[report(second, 15, 'Fixed acoustic array')],
             objectives=dict(add_loss=[dict(id='breakout_2', type='reach_area', callsigns=[second], center_nm=gate, radius_nm=lanes['exit_radius_nm'],
                                            count=1, text='Second Victor III crossed the southern barrier')],
                             update={'neutralize': dict(callsigns=[boat, second], text='Neutralize both Victor IIIs')}),
             message='TASKING UPDATE: the fixed array holds a second submerged contact near {pos}, accuracy about 15 nm, '
                     'heading for the same gap. It must not cross the barrier either; neutralizing the boats now means both.'),
    ]


def _carrier(d):
    cv, slava, raid = 'USS Dwight D. Eisenhower (CVN 69)', 'Slava', 'Backfire raid 1'
    target = [4.5, 3.0]
    second = d.pop('_delayed')[0]
    third = _moved(second, [118.0, 206.0], [target], callsign='Backfire raid 3')
    return [
        dict(id='slava_station', side='RED', at_s=0, variants=[
            dict(id='inshore', ai=[dict(units=[slava], patrol_nm=[[47.0, 24.0], [94.0, 66.0]])]),
            dict(id='northern', ai=[dict(units=[slava], patrol_nm=[[60.0, 70.0], [100.0, 90.0]])]),
            dict(id='eastern', ai=[dict(units=[slava], patrol_nm=[[70.0, 0.0], [110.0, 30.0]])])]),
        dict(id='raid_ingress', side='RED', at_s=0, variants=[
            dict(id='direct', ai=[dict(units=[raid], patrol_nm=[target])]),
            dict(id='from_the_north', ai=[dict(units=[raid], patrol_nm=[[40.0, 150.0], target])]),
            dict(id='from_the_east', ai=[dict(units=[raid], patrol_nm=[[150.0, 90.0], target])])]),
        # The second element goes when the Northern Fleet's own picture holds the carrier, or at
        # once if its cruiser is attacked, never before its window; otherwise it goes anyway later.
        dict(id='follow_on_raid', side='RED', at_s_window=[900, 1800],
             when=any_of(held('RED', [cv], 'CLASS_KNOWN'), damaged([slava])), latest_s_window=[2700, 3600], variants=[
                 dict(id='north_single', weight=2, reinforcements=[second]),
                 dict(id='north_pair', weight=1, reinforcements=[second, third]),
                 dict(id='east_single', weight=2, reinforcements=[_moved(second, [230.0, 60.0], [target])])]),
        dict(id='cruiser_report', at_s_window=[300, 900], unless=lost([slava]),
             intel=[report(slava, 15, 'Norwegian P-3 Orion')], ready=[ready(cv, 'cw90_a6e', 600)],
             objectives=dict(add=[bonus('strike_slava', [slava], 'Put a Harpoon into Slava', type='unit_damaged', health_below=0.85)]),
             message='TASKING UPDATE: a Norwegian Orion reports a Soviet cruiser, probably Slava, near {pos}, accuracy about '
                     '15 nm. She carries sixteen Bazalts. The reserve Intruders are being readied: a Harpoon hit on her is a '
                     'bonus task, and the air-defence watch is still the mission.'),
        # The watch is not over when the first two elements have gone home: a last one comes in the
        # final third, when the fighters have been cycling for an hour.
        dict(id='late_raid', side='RED', at_s_window=[4500, 5400], variants=[
            dict(id='north', reinforcements=[_moved(second, [100.0, 210.0], [target], callsign='Backfire raid 4')]),
            dict(id='east', reinforcements=[_moved(second, [230.0, 90.0], [target], callsign='Backfire raid 4')])]),
        dict(id='late_raid_intercept', chance=0.7, after=['late_raid'],
             message='Intercept: another Backfire element is airborne from the Kola and climbing out over the Norwegian Sea.'),
    ]


def _aegis(d):
    kasatonov, soob, kilo, cv = 'Admiral Kasatonov (461)', 'Soobrazitelny (531)', 'Kaluga (B-800)', 'USS Dwight D. Eisenhower (CVN 69)'
    base = 'Monchegorsk Air Base'
    return [
        dict(id='surface_group_axis', side='RED', at_s=0, variants=[
            dict(id='coastal', ai=[dict(units=[kasatonov], patrol_nm=[[70.3, 12.0], [156.3, -42.0]]),
                                   dict(units=[soob], patrol_nm=[[86.0, 0.0], [168.0, -54.0]])]),
            dict(id='northern', ai=[dict(units=[kasatonov], patrol_nm=[[90.0, 50.0], [150.0, 10.0]]),
                                    dict(units=[soob], patrol_nm=[[100.0, 45.0], [160.0, 0.0]])])]),
        # Monchegorsk brings its second Kinzhal element and escorts up on its own schedule, or at
        # once when its ships are hit or its own picture holds the carrier.
        dict(id='kinzhal_second_element', side='RED', at_s=0, latest_s_window=[1800, 3300],
             when=any_of(damaged([kasatonov, soob], 0.9), held('RED', [cv], 'CLASS_KNOWN')),
             ready=[ready(base, 'mig31k', 300), ready(base, 'su35s', 300)]),
        dict(id='kinzhal_intercept', chance=0.7, after=['kinzhal_second_element'],
             message='Intercept: Monchegorsk is arming a second Kinzhal element and its escort. Expect ballistic rounds '
                     'within the next half hour.'),
        dict(id='kilo_report', at_s_window=[600, 2100], unless=lost([kilo]),
             intel=[report(kilo, 8, 'Norwegian P-3C')],
             objectives=dict(add=[bonus('sink_kaluga', [kilo], 'Sink the Kilo inside the screen')]),
             message='TASKING UPDATE: a Norwegian P-3C reports a snorkelling submarine, probably the Kilo, near {pos}, accuracy '
                     'about 8 nm, inside the screen. Sinking her is a bonus task; Maud and the carrier are still the mission.'),
    ]


def _late(unit, position, patrol, i):
    return _moved(unit, position, patrol, callsign=f'Badger {5 + i}')


def _taiwan(d):
    reagan, nanchang, xian = 'USS Ronald Reagan (CVN 76)', 'Nanchang (101)', "Xi'an (153)"
    delayed = d.pop('_delayed')
    # One radar aircraft was the surface group's only eyes. Once it was lost the group sailed on
    # blind for the rest of the watch; the regiment has a second, ready for the late raid.
    wing = _unit(d, 'Huian Air Base')['air_wing']
    eye = next(entry for entry in wing if 'kj500' in entry['platform'])
    wing.append(dict(deepcopy(eye), first_modex=eye['first_modex'] + 1, ready_after_s=9000))
    southern = [_moved(u, [u['position_nm'][0] + 20.0, -120.0 - 8.0 * i], [[0.0, -60.0], [109.6, -24.0]]) for i, u in enumerate(delayed)]
    return [
        dict(id='follow_on_raid', side='RED', at_s_window=[1200, 2400], when=held('RED', [reagan], 'CLASS_KNOWN'),
             latest_s_window=[3000, 4500], variants=[
                 dict(id='northern_axis', reinforcements=delayed),
                 dict(id='southern_axis', reinforcements=southern)]),
        dict(id='huian_second_element', side='RED', at_s=0, when=held('RED', [reagan], 'CLASS_KNOWN'),
             latest_s_window=[2400, 4200], ready=[ready('Huian Air Base', 'j16', 600)]),
        dict(id='group_report', at_s_window=[900, 2100], unless=lost([nanchang, xian]),
             intel=[report(nanchang, 20, 'Kadena P-8')],
             objectives=dict(add=[bonus('surface_group', [nanchang, xian], "Neutralize Nanchang and Xi'an")]),
             message="TASKING UPDATE: Kadena's P-8 reports the PLAN surface group near {pos}, accuracy about 20 nm, working "
                     "south. Neutralizing Nanchang and Xi'an is a bonus task; the five-hour watch is still the mission."),
        # Past the middle of the watch the other side tries again, from whichever side it did not
        # commit to before anyone could know.
        dict(id='late_raid', side='RED', at_s_window=[10800, 12600], variants=[
            dict(id='northern_axis', reinforcements=[_late(u, u['position_nm'], u['patrol_nm'], i) for i, u in enumerate(delayed)]),
            dict(id='southern_axis', reinforcements=[_late(u, u['position_nm'], u['patrol_nm'], i) for i, u in enumerate(southern)])]),
        dict(id='late_raid_intercept', chance=0.7, after=['late_raid'],
             message='Intercept: a third pair of H-6 bombers has taken off from the mainland. Expect them within the hour.'),
    ]


def _hormuz(d):
    tankers = ['MT Gulf Horizon', 'MT Ras Laffan Pride', 'MT Aegean Dawn']
    boat = _unit(d, 'Peykaap 1')
    batteries = {u['callsign']: u for u in d.pop('_delayed')}
    qeshm, ballistic = batteries['Qeshm coastal battery'], batteries['Bandar Abbas ballistic battery']

    def swarm(origin, route):
        return [_moved(boat, [origin[0] + 1.2 * (i % 2), origin[1] - 1.0 * i], route, callsign='Peykaap %d' % (7 + i)) for i in range(4)]
    d['first_orders'] = [o.replace(DRONE_ORDER, DRONE_ORDER + ' Shooting down both Mohajers is a bonus task from the start.')
                         for o in d['first_orders']]
    return [
        # The convoy passing Larak, as Iran's own plot shows it, is the signal for a second swarm,
        # from ahead or from astern.
        dict(id='second_swarm', side='RED', chance=0.6, when=held('RED', tankers, center_nm=[-13.4, 12.0], radius_nm=8), variants=[
            dict(id='from_larak', reinforcements=swarm([-12.0, 30.0], [[0.0, 15.0], [13.0, -3.0]])),
            dict(id='from_qeshm', reinforcements=swarm([-30.0, 22.0], [[-20.0, 16.0], [-6.0, 10.0], [8.0, 2.0]]))]),
        dict(id='swarm_sighted', chance=0.7, after=['second_swarm'], intel=[report('Peykaap 7', 4, 'Omani coastal radar')],
             message='Omani coastal radar: a second group of fast boats near {pos}, accuracy about 4 nm, heading for the lane.'),
        dict(id='periscope_report', at_s_window=[900, 2700], unless=lost(['Ghadir']),
             intel=[report('Ghadir', 3, 'UKMTO relay from a dhow')],
             message="UKMTO relays a dhow's sighting of a periscope in the outbound lane near {pos}, accuracy about 3 nm."),
        # The shore batteries are mobile launchers in their hides when the convoy forms up. Fielded
        # from the first second, both had a salvo in the air at 72 s on every seed, from 15 nm,
        # before an escort could be placed or the battery even seen: the strait was a firing range,
        # not a command problem. The Qader battery comes out on its own clock; the ballistic
        # battery once a drone has passed it a tanker. Either one radiates or fires once it is up,
        # and only then can it be found and struck.
        dict(id='qeshm_battery_up', side='RED', at_s_window=[600, 900], reinforcements=[qeshm]),
        dict(id='ballistic_battery_up', side='RED', at_s_window=[900, 1500], when=held('RED', tankers, 'CLASS_KNOWN'),
             latest_s_window=[2400, 3000], reinforcements=[ballistic]),
        # The bonus for the drones is on offer from the first second, as the first orders say, not
        # added by the fire mission: added there, a force that killed them early, as the orders
        # advise, was never offered it, and one that let the fire come and killed them afterwards
        # was paid for waiting. It enters by event because the authoring checks know a base's
        # aircraft by callsign only through the events. Both drones down before the battery is up
        # still calls the fire mission off.
        dict(id='drones_spotting', at_s=0, objectives=dict(add=[bonus('drones_down', DRONES, 'Shoot down both Mohajer drones')])),
        dict(id='fire_mission', chance=0.7, after=['ballistic_battery_up'],
             unless=lost(DRONES),
             objectives=dict(update={'drones_down': dict(text='Shoot down both Mohajer drones spotting for the Khalij Fars battery')}),
             message='TASKING UPDATE: intercepts show a Mohajer passing a tanker\'s position to the Khalij Fars battery. Expect '
                     'ballistic fire on the convoy for as long as a drone is up to spot for it.'),
    ]


def _fujairah(d):
    return [
        dict(id='port_report', at_s_window=[1200, 2400], unless=lost(['Peykaap 1', 'Peykaap 2', 'Peykaap 3', 'Peykaap 4']),
             intel=[report('Peykaap 1', 5, 'Omani coastal radar')],
             message='Omani coastal radar: fast boats southbound near {pos}, accuracy about 5 nm. They may be coming for the clearance force.'),
        dict(id='periscope_report', at_s_window=[2400, 4800], chance=0.8, unless=lost(['Ghadir']),
             intel=[report('Ghadir', 3, 'Dhow master')],
             message='A dhow master reports a periscope near {pos}, accuracy about 3 nm, between the tankers and the anchorage.'),
    ]


def _tartus(d):
    mistral, base, battery = 'FS Mistral (L 9013)', 'Khmeimim Air Base', 'Tartus coastal battery'
    box = next(o for o in d['objectives']['victory'] if o['id'] == 'holding_box')['center_nm']
    moved = [round(box[0] - 15.0, 4), box[1]]
    strikers = ['Fullback 21', 'Fullback 22', 'Fullback 23', 'Fullback 24']
    return [
        dict(id='strike_axis', side='RED', at_s=0, variants=[
            dict(id='direct', ai=[dict(units=strikers, patrol_nm=[[39.6, 12.0], [-19.8, -24.0]])]),
            dict(id='north_of_cyprus', ai=[dict(units=strikers, patrol_nm=[[30.0, 90.0], [-60.0, 80.0], [-50.0, -10.0]])]),
            dict(id='from_the_south', ai=[dict(units=strikers, patrol_nm=[[40.0, -40.0], [-20.0, -45.0]])])]),
        # Mistral getting well under way east (past about 32°20'E), as Russia's own plot shows her,
        # is what Khmeimim waits for; a transit held back for the picture, or never seen, leaves it to
        # its own time.
        dict(id='khmeimim_surge', side='RED', at_s=0, when=held('RED', [mistral], center_nm=[-75.0, -26.0], radius_nm=15),
             latest_s_window=[7200, 10800],
             ready=[ready(base, 'su34', 300), ready(base, 'su35s', 300)]),
        dict(id='surge_intercept', chance=0.7, after=['khmeimim_surge'],
             message='Akrotiri intercepts: Khmeimim is arming its second strike element.'),
        # Whether and when Akrotiri fixes the battery is drawn; it needs the battery to have radiated.
        dict(id='bastion_located', chance=0.65, at_s_window=[600, 2400], when=dict(type='emitting', callsigns=[battery]),
             intel=[report(battery, 4, 'Akrotiri ELINT')],
             ai=[dict(units=[mistral], patrol_nm=[moved])],
             objectives=dict(update={'holding_box': dict(center_nm=moved, text='Mistral reached the moved holding box'),
                                     'holding_box_handover': dict(center_nm=moved)}),
             message='TASKING UPDATE: ELINT has the Bastion battery radiating near {pos}, accuracy about 4 nm. Mistral\'s '
                     'holding box moves 15 nm west, to %s, outside its reach. The five-minute hold counts in the new box.'
                     % chart_text(d, moved)),
        dict(id='kilo_report', at_s_window=[900, 2400], unless=lost(['Krasnodar (B-265)']),
             intel=[report('Krasnodar (B-265)', 6, 'RAF Poseidon')],
             message='An RAF Poseidon reports a possible snorkel near {pos}, accuracy about 6 nm, on Mistral\'s side of the lane.'),
    ]


REACTIONS = {
    'cold_war_01_convoy': _convoy, 'cold_war_02_barrier': _barrier, 'cold_war_03_carrier': _carrier,
    'aegis_bastion': _aegis, 'pacific_02_taiwan_strait': _taiwan, 'gulf_01_hormuz': _hormuz, 'med_01_tartus': _tartus,
    'gulf_02_fujairah': _fujairah,
}


# --- The opposing force's mission plans, one per command problem -------------------------------
# scripts/systems/ai_plan.gd documents the schema. A plan gives the enemy an objective to pursue on
# its own picture (a merchant, the carrier, a boat to see through the gap, a base to hold) instead of
# the nearest contact; it never names a player's unit and never knows where one is. The numbers are
# GAMEPLAY_ESTIMATE: tuned so the plan is pursued without making the operation unwinnable.

def plan(pid, kind, units=(), **keys):
    out = dict(id=pid, faction='RED', kind=kind)
    if units:
        out['units'] = list(units)
    out.update(keys)
    return out


def _join(d, pid, callsigns=(), wing=(), role=None):
    """Tag units, reinforcements (in every variant) and air-wing elements for a plan: a unit that
    enters later joins it on arrival, and one element of a base's wing can join without the base,
    whose other aircraft keep flying their own routes."""
    def tag(entry):
        entry['ai_plan'] = pid
        if role:
            entry['ai_role'] = role
    shapes = [s for e in d['events'] for s in [e] + e.get('variants', [])]
    for u in d['units'] + [r for s in shapes for r in s.get('reinforcements', [])]:
        if u['callsign'] in callsigns:
            tag(u)
    for host, platform in wing:
        for entry in _unit(d, host).get('air_wing', []):
            if platform in entry['platform']:
                tag(entry)


def _convoy_plans(d):
    # The corvette is after the cargo ship, not the frigates: once its own radar has classified a
    # merchant on the route it closes on her and fires at her first. An escort that comes close is
    # still fought, with half her missiles (AIController keeps the rest for the merchant). At the
    # missiles' own reach the frigates took all of them. A second corvette joins the hunt on arrival.
    _join(d, 'convoy_strike', ['Soviet missile corvette 2 (Nanuchka III)'])
    return [plan('convoy_strike', 'attack_shipping', ['Soviet missile corvette (Nanuchka III)'], priorities=['merchant'],
                 objective_nm=[1.6, 3.6], area_radius_nm=25, threat_nm=18, budget=6, assess_s=300)]


def _barrier_plans(d):
    # The Victor III keeps its own breakout; a second boat, when one comes, covers it through the
    # gap from a close screen and fires only at what closes on it.
    _join(d, 'breakout', ['Soviet submarine 2 (Victor III)'], role='escort')
    return [plan('breakout', 'protect_breakout', protect=['Soviet submarine (Victor III)'], screen_nm=4, engage_within_nm=8)]


def _carrier_plans(d):
    # Slava and the Backfires are after the carrier where the Northern Fleet expects her, and fire
    # at her once their own sensors have classified her, from separate bearings; an escort is shot
    # at only when it closes. Later raid elements join on arrival.
    _join(d, 'carrier_strike', ['Backfire raid 2', 'Backfire raid 3', 'Backfire raid 4'])
    return [plan('carrier_strike', 'threaten_carrier', ['Slava', 'Backfire raid 1'], objective_nm=[4.5, 3.0], area_radius_nm=60,
                 package=2, assembly_window_s=600, axes_deg=[-35, 35, 0], budget=8, assess_s=420, threat_nm=20)]


def _aegis_plans(d):
    # The Kinzhal carriers and the surface group are after the carrier, not the pickets in front of
    # her; the Orlan scouts for them. The fighters escort on their own judgement.
    base = 'Monchegorsk Air Base'
    _join(d, 'carrier_strike', wing=[(base, 'mig31k')])
    _join(d, 'carrier_strike', wing=[(base, 'orlan')], role='recon')
    return [plan('carrier_strike', 'threaten_carrier', ['Admiral Kasatonov (461)', 'Soobrazitelny (531)'], objective_nm=[-30.0, 36.0],
                 area_radius_nm=60, spread_deg=80, budget=8, assess_s=480, threat_nm=25)]


def _taiwan_plans(d):
    # The surface group, the bombers and the ballistic battery strike the carrier together once the
    # KJ-500 or a ship has classified her, on separate axes and within one round budget, instead of
    # each emptying its launchers at the first ship it sees. The fighters fly their own sweeps.
    _join(d, 'carrier_strike', ['Badger 3', 'Badger 4', 'Badger 5', 'Badger 6'])
    _join(d, 'carrier_strike', wing=[('Huian Air Base', 'kj500')], role='recon')
    return [plan('carrier_strike', 'threaten_carrier', ['Nanchang (101)', "Xi'an (153)", 'Xuzhou (530)', 'Badger 1', 'Badger 2',
                                                        'PLARF battery, Fujian interior'],
                 objective_nm=[105.0, -15.0], area_radius_nm=80, package=3, assembly_window_s=900, spread_deg=120,
                 budget=8, assess_s=600, threat_nm=25)]


def _hormuz_plans(d):
    # The swarm is after the tankers, not the destroyers, and a second swarm joins it on arrival.
    # The submarines are left on their own patrols across the lane, where a tanker is what they
    # meet: a boat deep off the link holds only its own sonar picture, so it could not be sent to a
    # bearing the plan picked from the shore radars' plot. Batteries, frigates and drones fight on
    # their own judgement.
    _join(d, 'tanker_war', ['Peykaap %d' % i for i in range(7, 11)])
    return [plan('tanker_war', 'attack_shipping', ['Peykaap %d' % i for i in range(1, 7)],
                 priorities=['tanker', 'merchant'], objective_nm=[13.4, -3.0], area_radius_nm=45, threat_nm=6,
                 salvo=2, budget=6, assess_s=300)]


def _fujairah_plans(d):
    return [plan('break_the_sweep', 'attack_shipping', ['Peykaap %d' % i for i in range(1, 5)],
                 priorities=['tanker', 'auxiliary', 'littoral'], objective_nm=[2.0, -4.0], area_radius_nm=30, threat_nm=6,
                 salvo=2, budget=4, assess_s=300)]


def _tartus_plans(d):
    # The frigate and the corvette hold the sea off Tartus, where the battery covers them, and fight
    # what enters it rather than steaming out to meet the transit; Khmeimim's strike element is after
    # the amphibious ship, with the Il-38N looking for her.
    base = 'Khmeimim Air Base'
    _join(d, 'amphibious_strike', wing=[(base, 'su34')])
    _join(d, 'amphibious_strike', wing=[(base, 'il38')], role='recon')
    return [
        plan('tartus_defence', 'defend_installation', ['Admiral Grigorovich (494)', 'Vyshny Volochyok (609)'],
             protect=['Tartus coastal battery'], area_radius_nm=70, leash_nm=80, threat_nm=15),
        plan('amphibious_strike', 'attack_shipping', priorities=['amphibious', 'carrier'], objective_nm=[-40.0, -25.0],
             area_radius_nm=60, spread_deg=60, budget=6, assess_s=300, threat_nm=15),
    ]


ENEMY_PLANS = {
    'cold_war_01_convoy': _convoy_plans, 'cold_war_02_barrier': _barrier_plans, 'cold_war_03_carrier': _carrier_plans,
    'aegis_bastion': _aegis_plans, 'pacific_02_taiwan_strait': _taiwan_plans, 'gulf_01_hormuz': _hormuz_plans,
    'med_01_tartus': _tartus_plans, 'gulf_02_fujairah': _fujairah_plans,
}


def _domain(platform):
    """A catalogue platform's domain, read from its resource as the builders write it."""
    for folder in (ROOT / 'data/platforms').iterdir():
        path = folder / (platform + '.tres')
        if path.exists():
            for line in path.read_text().splitlines():
                if line.startswith('domain = '):
                    return json.loads(line.split('= ', 1)[1])
            return 'surface'
    raise ValueError('unknown platform ' + platform)


# --- The player's opening order: the main body on its route, the escorts on their stations ------
# A force that opened every operation "steady on" its authored heading, with no route and no
# station, left the commander to rebuild by hand what any group sails with: a guide on her track
# (PIM) and a screen formed on her. Return to Station meant nothing until he had. Each operation
# now opens with its guide following the route the mission gives her (a transit sails it once; a
# watch keeps a circuit on its station), the escorts formed on the guide where the builder placed
# them, and pickets sailing their own lines. Consorts' stations are worked out from the authored
# positions, so the opening picture is the one the scenario was balanced on.

WATCH_LEG_NM = 25.0  # one leg of a watch circuit along the guide's authored course. GAMEPLAY_ESTIMATE.

OPENINGS = {
    'cold_war_01_convoy': dict(guide='MV North Star', route='handover',
                               consorts=['USS Elrod (FFG 55)', 'USS Nicholas (FFG 47)']),
    # The barrier ships walk the lines the builder gives them across the transit lanes.
    'cold_war_02_barrier': dict(pickets={'USS Spruance (DD 963)': None, 'USS Dallas (SSN 700)': None}),
    'cold_war_03_carrier': dict(guide='USS Dwight D. Eisenhower (CVN 69)', watch=True,
                                consorts=['USS Bunker Hill (CG 52)', 'USS Spruance (DD 963)']),
    'aegis_bastion': dict(guide='USS Dwight D. Eisenhower (CVN 69)', watch=True,
                          consorts=['USS Truxtun (DDG 103)', 'HNoMS Fridtjof Nansen (F 310)', 'HNoMS Maud (A 530)'],
                          pickets={'USS Jack H. Lucas (DDG 125)': None, 'USS Gettysburg (CG 64)': None}),
    'pacific_02_taiwan_strait': dict(guide='USS Ronald Reagan (CVN 76)', watch=True,
                                     consorts=['USS Robert Smalls (CG 62)', 'USS Rafael Peralta (DDG 115)', 'USS Jack H. Lucas (DDG 125)'],
                                     pickets={'JS Maya (DDG 179)': None, 'JS Akizuki (DD 115)': None}),
    # The tankers sail the lane in their own column on the shared route, at their own 13 knots: a
    # VLCC formed as a consort would hold the guide four knots under her best, and the transit
    # would no longer fit its window. The escorts are formed on the lead tanker.
    'gulf_01_hormuz': dict(guide='MT Gulf Horizon',
                           consorts=['USS Paul Ignatius (DDG 117)', 'HMS Duncan (D 37)', 'FS Languedoc (D 653)'],
                           column=['MT Ras Laffan Pride', 'MT Aegean Dawn']),
    'med_01_tartus': dict(guide='FS Mistral (L 9013)',
                          consorts=['FS Charles de Gaulle (R 91)', 'ITS Andrea Doria (D 553)', 'FS Provence (D 652)']),
}


def _bearing(a, b):
    return math.degrees(math.atan2(b[0] - a[0], b[1] - a[1])) % 360.0


def _station(guide, consort, axis):
    """The consort's offset from the guide in the guide's frame (x to starboard, y ahead)."""
    dx = consort['position_nm'][0] - guide['position_nm'][0]
    dy = consort['position_nm'][1] - guide['position_nm'][1]
    r = math.radians(axis)
    ahead = dx * math.sin(r) + dy * math.cos(r)
    starboard = dx * math.cos(r) - dy * math.sin(r)
    return [round(starboard, 1), round(ahead, 1)]


def _opening_order(d):
    plan = OPENINGS.get(d['id'])
    if plan is None:
        return
    for name, line in plan.get('pickets', {}).items():
        u = _unit(d, name)
        if line is not None:
            u['patrol_nm'] = [list(p) for p in line]
        u.update(follow_route=True, route_circuit=True)
    if 'guide' not in plan:
        return
    guide = _unit(d, plan['guide'])
    if plan.get('watch'):
        # A watch station: out along the authored course and back, the screen held on that axis
        # so it does not swing round the carrier at every turn.
        axis = float(guide['heading_deg'])
        start = guide['position_nm']
        r = math.radians(axis)
        out = [round(start[0] + WATCH_LEG_NM * math.sin(r), 4), round(start[1] + WATCH_LEG_NM * math.cos(r), 4)]
        guide.update(patrol_nm=[out, list(start)], follow_route=True, route_circuit=True)
    else:
        if plan.get('route'):
            box = next(o for o in d['objectives']['victory'] if o['id'] == plan['route'])['center_nm']
            guide['patrol_nm'] = [list(box)]
        guide['follow_route'] = True
        axis = round(_bearing(guide['position_nm'], guide['patrol_nm'][0]), 1)
        guide['heading_deg'] = axis
    for name in plan.get('column', []):
        u = _unit(d, name)
        u.update(patrol_nm=[list(p) for p in guide['patrol_nm']], follow_route=True,
                 heading_deg=round(_bearing(u['position_nm'], guide['patrol_nm'][0]), 1))
    for name in plan['consorts']:
        u = _unit(d, name)
        u.update(formation_leader=guide['callsign'], formation_offset_nm=_station(guide, u, axis),
                 heading_deg=guide['heading_deg'], speed_kn=guide['speed_kn'])
        if plan.get('watch'):
            u['formation_axis_deg'] = axis


def _check_geometry(d):
    """The builders check the opening force against the coast before this pass runs. Units that
    enter by event, routes an event gives a unit, boxes it moves and the opening routes this pass
    writes are checked here the same way."""
    import geography as g
    units, boxes = [u for u in d['units'] if u.get('follow_route')], []
    for e in d['events']:
        for shape in [e] + e.get('variants', []):
            units.extend(shape.get('reinforcements', []))
            for order in shape.get('ai', []):
                for name in order['units']:
                    host = next((u for u in d['units'] if u['callsign'] == name), None)
                    if host is not None and 'patrol_nm' in order:
                        units.append(dict(host, callsign='%s (%s)' % (name, e['id']), patrol_nm=order['patrol_nm']))
            update = shape.get('objectives', {})
            for change in update.get('update', {}).values():
                if 'center_nm' in change:
                    boxes.append(dict(id=e['id'], type='reach_area', center_nm=change['center_nm']))
            boxes.extend(o for o in update.get('add', []) + update.get('add_loss', []) if o['type'] == 'reach_area')
    g.validate_scenario(dict(id=d['id'], terrain=d['terrain'], units=units, objectives=dict(victory=boxes)), _domain)


def enhance(d):
    from recognition_brief import apply_recognition_brief
    apply_recognition_brief(d)
    if d.get('operation_revision', 0) >= REVISION:
        return d
    sid = d['id']
    d['operation_revision'] = REVISION
    if sid in LIFELINE:
        # The relay builder supplies its own exercise teams, time trials and tasks.
        _check_geometry(d)
        unique_wing_callsigns(d)
        return d
    d['collection'] = 'operations' if sid in PLANS else 'exercises'
    if sid not in PLANS:
        return d
    d['operation_plan'] = [dict(title=f'{i+1:02d} / {title}', task=task) for i, (title, task) in enumerate(PLANS[sid])]
    original = d['objectives']['victory']
    # Full carrier watches cannot be ended early by killing a cruiser while follow-on aircraft
    # are still scheduled. The surface targets come back as bonus tasks once they are reported.
    if sid in RECOVER and d.get('victory_mode') == 'any':
        original = [o for o in original if o['type'] == 'time_elapsed']
        d['victory_mode'] = 'all'
    d['objectives']['victory'] = original
    # Arrival and the following hold share a chart label, even if a tasking update moves the box.
    handovers = {
        'cold_war_01_convoy': ('North Star handover', 'MV North Star'),
        'gulf_02_fujairah': ('Fujairah anchorage', 'both tankers'),
        'gulf_01_hormuz': ('Tanker handover', 'at least two tankers'),
        'med_01_tartus': ('Mistral holding area', 'FS Mistral'),
    }
    for o in list(original):
        if o['type'] == 'reach_area':
            o['phase_only'] = True
            o['chart_label'], vessels = handovers.get(sid, ('Handover', 'the required vessels'))
            hold = deepcopy(o)
            hold.update(id=o['id']+'_handover', type='hold_area', seconds=300, phase_only=False,
                        after=[o['id']], text=f'Keep {vessels} inside the marked area for five continuous minutes')
            d['objectives']['victory'].append(hold)
    if sid in RECOVER:
        d['objectives']['victory'].append(dict(id='recover_air_plan', type='aircraft_recovered', faction='BLUE',
            count=1, text='Recover at least one aircraft after a sortie'))
    d['objectives']['text'] = ' '.join(task for _, task in PLANS[sid])
    d['commander_intent'] = PLANS[sid][-1][1]
    d['first_orders'].append('Press F1 during play to review the operation sequence, task progress and changes to your orders.')
    for host in d['units']:
        host['aviation_reload_cycles'] = 2
        if host['faction'] == 'BLUE' and host['platform'] in ('usn_cvn_nimitz', 'usn_cvn_ford'):
            _modern_wing(host)
        # Shore attacks arrive in elements rather than one opening dump of every airframe.
        elif host['faction'] == 'RED' and host.get('air_wing'):
            wing = []
            for entry in host['air_wing']:
                first = deepcopy(entry)
                if entry['count'] >= 2 and any(k in entry['platform'] for k in ('bomber', 'strike', 'tu22', 'fighter')):
                    first['count'] = max(1, entry['count']//2)
                    later = deepcopy(entry)
                    later['count'] -= first['count']
                    later['first_modex'] = entry.get('first_modex', 1) + first['count']
                    decided = any(k in entry['platform'] for k in EVENT_READINESS.get(sid, ()))
                    later['ready_after_s'] = READINESS_FALLBACK_S if decided else 2400
                    wing.extend([first, later])
                else:
                    wing.append(first)
            host['air_wing'] = wing
        elif host['platform'] == 'cw90_nimitz':
            # A fleet-defence detachment with a small period strike element: four A-6E TRAM with
            # Harpoon, two on deck and two in reserve. No Hornet, Prowler or tanker squadrons.
            host['air_wing'] = [dict(platform=p, count=n, callsign=call, first_modex=first, ready_after_s=delay)
                for p,n,call,first,delay in [('cw90_f14a',4,'Tomcat',101,0),('cw90_f14a',8,'Tomcat',105,1800),
                  ('cw90_e2c',1,'Hawkeye',601,0),('cw90_e2c',3,'Hawkeye',602,1200),
                  ('cw90_a6e',2,'Intruder',501,0),('cw90_a6e',2,'Intruder',503,2400),
                  ('cw90_s3a',4,'Viking',701,0),('cw90_sh3h',4,'Sea King',801,0)]]
    # The hand-placed follow-on raids leave the opening force and enter by event, without
    # adding weapons or changing their authored ingress.
    delayed = [u for u in d['units'] if (sid=='cold_war_03_carrier' and u['callsign']=='Backfire raid 2') or
                (sid=='pacific_02_taiwan_strait' and u['callsign'] in ('Badger 3','Badger 4')) or
                (sid=='gulf_01_hormuz' and u['callsign'] in HORMUZ_BATTERIES)]
    d['units'] = [u for u in d['units'] if u not in delayed]
    d['_delayed'] = delayed
    _opening_order(d)
    d['events'] = REACTIONS[sid](d)
    d.pop('_delayed', None)
    d['ai_plans'] = ENEMY_PLANS[sid](d)
    _check_geometry(d)
    unique_wing_callsigns(d)
    for old in ('CVW-3 det', 'CVW-5 det'):
        d['forces'] = d.get('forces', '').replace(old, 'fictional 59-aircraft wing')
    if sid == 'pacific_02_taiwan_strait':
        d['forces'] = d['forces'].replace('4 H-6J airborne', 'H-6J in successive raid elements')
    if sid == 'cold_war_03_carrier':
        d['description'] = d['description'].replace('Two Backfire-C aircraft are inbound', 'Backfire-C aircraft approach in separate raid elements')
        d['description'] = d['description'].replace('Tomcats, Hawkeye, Vikings and Sea Kings', 'Tomcats, Hawkeyes, Vikings, Sea Kings and four Harpoon-armed Intruders')
        d['forces'] = d['forces'].replace('F-14A+, E-2C, S-3A', 'F-14A+, E-2C, A-6E, S-3A').replace('2 Backfire-C', 'Backfire-C raid elements')
        d['first_orders'][-2] = ('Reserve SM-2 for leakers and recall aircraft before fuel exhaustion. The Intruders can strike Slava '
                                 'from outside her SA-N-6 once she is located and classified; that is a bonus, not the task.')
    d['force_note'] = ('This operation uses real geography and fictional deployments. '
                       'Readiness, stores and performance are game estimates.')
    for host in d['units']:
        if host['faction'] == 'BLUE' and host['platform'] in ('cw90_nimitz', 'usn_cvn_nimitz', 'usn_cvn_ford'):
            count = sum(section['count'] for section in host['air_wing'])
            d['force_note'] += f" {host['callsign']} carries {count} aircraft. Some begin in reserve."
            break
    return d


if __name__ == '__main__':
    import outcomes
    for path in sorted((ROOT/'data/scenarios').glob('*.json')):
        d = json.loads(path.read_text())
        enhance(d)
        outcomes.apply(d)
        path.write_text(json.dumps(d, indent=2, ensure_ascii=False)+'\n')
    ops = sum(path.stem in PLANS or path.stem in LIFELINE for path in (ROOT/'data/scenarios').glob('*.json'))
    total = len(list((ROOT/'data/scenarios').glob('*.json')))
    print(f'Updated {ops} operations; retained {total - ops} exercises.')
