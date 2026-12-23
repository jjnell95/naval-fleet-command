# Fleet presentation assets

All meshes are original procedural game art. They show public recognition features and approximate class proportions; they are not engineering models or exact representations of an individual hull, airframe or weapon variant. No Jane's assets, downloaded military meshes or technical drawings are included.

## Mission portraits

The operations desk uses 960 × 480 WebP stills from the running observer, including the selected class's own starting air wing. Keep the WebP sources lossless. Godot imports each one with lossy compression at 0.88 for the game. The stills carry no unit names. A mission whose featured class has no still uses its regular reference art. After changing a featured model or the sea and sky, use the `--portraits` command in [DEVELOPING.md](../DEVELOPING.md). Inspect the result before copying the images to `assets/ui/operations/` and reimporting.

## Rescue crew

Rebuild `assets/observer/rescue.glb` with `python3 tools/art/build_rescue_props.py`, then run the Godot import. The basket, winch, crew and cabin entrance use the same palette and metres as our deck models. The body and limb pivots are named in the builder. The transfer uses a common set of props for eight aircraft and represents the progress of a game order. Its timing and layout are illustrative.

When changing a rescue airframe, check the attachment points in `scripts/ui/world_rescue.gd`. The camera projects the model's outline and its ship's painted landing circle in one shot. Run `tests/test_world_rescue.gd` and the Air Operations playtest with `--rescue-only --capture` to check the view, including a save on deck.

## Carrier decks

Both Nimitz models, Ford, America, Mistral, Charles de Gaulle and Queen Elizabeth use `tools/art/carrier_detail.py` with the deck plan from `build_flattops.py`. Their class portraits show an empty deck. The observer adds the assigned wing to these ships and Wasp. It combines each stationary type into one mesh in the parked pose and animates the departing aircraft separately. Only the friendly ship in focus or a nearby base of the followed aircraft uses the deck pool.

After changing a hull, rebuild its model and portraits and reimport. Then run `godot --headless --script tools/art/bake_light_points.gd` to update the ship centreline, waterline contact, deck elevation and paint anchors. The tests in `tests/test_carrier_deck.gd` use actual ship and aircraft models.

The same bake cuts every imported surface ship at its waterline. It writes the aft and forward ends and beam to `WATER_CONTACT`. Each `WATER_SECTIONS` entry stores the offset from the course line and 96 RGB8 samples. Red gives the outer half-width, green the inner edge of a side hull and blue the half-width of a central hull between them. All three use half the beam as the unit. The observer shares one small texture per ship design and starts the wake at the measured stern. Run `test_world_finishes.gd` to compare the table with the imported meshes and `test_storm_sea.gd` to check the water and wake in the scene.

The four angled centreline builders record the endpoints of the painted dashes in metres relative to the flight deck centre. The light bake writes these to `LANDING_LANES`. The display uses them for a short approach and roll. A parked aircraft keeps its own scale independent of the carrier mesh. Check the wheels against the deck masks with `tests/test_carrier_deck.gd`.

## Civilian vessels

`tools/art/build_merchants.py` builds the original bulk carrier, period freighter, crude tanker and trawler. The models depict generic trades. They have no military bow numbers, flag or implied nationality. The merchant waterline is relative to the centre of the exported model. Each deck camera uses that same frame.

```sh
models="civ_merchant_bulk cw90_merchant civ_tanker_vlcc civ_fishing_trawler"
python3 tools/art/build_models.py $models
python3 tools/art/bake_hull_shade.py $models
godot --headless --import --quit
godot --headless --script tools/art/bake_light_points.gd
godot --audio-driver Dummy --resolution 1600x900 --script tools/art/render_assets.gd -- --raw-dir=res://work/civil $models
godot --headless --import --quit
```

## Shipboard cameras and small decks

The hull builders set three posts in the model's local metre coordinates. The bake converts these to the same frame as the light points and deck markings. `tools/art/build_working_decks.py` details the seven hospital, landing and support ships built in `build_models.py` and `build_lifeline_ships.py`. The bake records pad centres in `HELIPADS` and additional spots relative to that point in `LANDING_OFFSETS`. Keep the aircraft positions, painted circles and `DECK_LAMPS` together when changing a deck. The display assigns departures in roster order and visiting flights in ID order.

For tailwheel helicopters the bake finds the lowest supporting edge below the cabin, then records its angle and height. The parked mesh, departure and final touchdown use these same two numbers. Check both sets of tires on a listing deck with `tests/test_carrier_deck.gd`. To inspect the three eye positions on four different ships, run the observer gallery with `--aboard`.

The older US escorts use the same bow, flag and pad conventions as the modern ships. A French ship flies a tricolour, a British one a White Ensign, and Italian, Japanese and Norwegian ships their own naval ensigns. The shipboard helicopter builders in `build_deck_air.py` share glazing, hinges and lettering with `build_rescue_air.py`. The 1990 SH-60B and the Panther also use the latter.

## Shading on the selected hull

`tools/art/bake_hull_shade.py` reads the game's GLBs and measures how much of the space near a point is covered by nearby surfaces. Each sheet in `observer/shade/` holds 96 horizontal sections in 12 rows of eight. The hull spans ten model units, with five empty voxels at each end. Leave mipmaps off so neighbouring sections stay separate. These greyscale values are linear data.

The observer samples two adjacent sections a short distance out from each visible surface. Only the camera subject loads a sheet. The ship retains its texture through speed changes, and the pool retains the original shared materials. Performance mode skips the effect.

Regenerate and check from the project root with NumPy, SciPy, trimesh and Pillow installed.

```sh
python3 tools/art/bake_hull_shade.py usn_sub_ohio
python3 tools/art/bake_hull_shade.py --check
```

## Landing surfaces

The observer draws contact shadows from the stance and shape of each aircraft. On ships, an outline from the upward-facing flight deck triangles clips them at the deck edge. The origin matches the landing area stored in `tools/art/render_manifest.json`. Each mask holds four samples per metre along X and Z. A black margin around the outside keeps a wing projecting over the sea from casting a shadow there.

Regenerate with `python3 tools/art/bake_deck_masks.py` and verify with `--check`. Keep these single-channel images lossless. Leave mipmaps and 3D compression detection off.

## Weather and observer framing

Run `python3 tools/art/build_cloud_field.py` to reproduce `ui/cloud_field.png`. The three seamless channels describe banks, billows and fine turbulence. Leave mipmaps on in the import settings. The observer combines the channels with the mission weather and sun direction.

The light-point bake also writes a set of extreme vertices for each aircraft, including the discs swept by its moving blades. Re-run `godot --headless --script tools/art/bake_light_points.gd` after importing changed aircraft. The bake also stores extreme vertices of each submarine in `DIVE_HULLS`. Both cameras read these small outlines at runtime, so a change of view never has to scan a whole mesh. Run the observer gallery with `--submerged` for hull clearance at different depths and angles, or `--airframes` for aircraft.

## Runtime assets

| File | Purpose |
| --- | --- |
| `platforms/<id>_beauty.png` | Lit three-quarter model in the unit card and mission menu |
| `platforms/<id>_plan.png` | Colour plan view for the tactical map's graphic symbols; bow right, 1.10 framing margin. Imported no larger than 384 px (`process/size_limit=384` in its `.import`; a new platform needs it too) |
| `platforms/<id>_profile.png` | Original monochrome recognition drawing retained as a fallback |
| `weapons/<id>_beauty.png` | Weapon-family recognition render |
| `platforms/<id>_thumb.png`, `weapons/<id>_thumb.png` | 240 × 128 gallery and loadout thumbnails |
| `models/<id>.glb` | Interactive inspection model; centred, longest dimension normalised to 10 units |
| `models/manifest.json` | Model type and triangle count for each asset |

The presentation set contains 205 platform and 148 weapon models (`models/manifest.json` is the authoritative list; the totals include the 1990 and 2027 catalogues). Ships have separate paint, non-skid deck, radar, glazing, metal and underwater-hull finishes. The Burke models have revised proportions, individually modelled VLS hatches, bridge windows, railings, life rafts and flight-deck markings. Carriers have recovery-lane markings and parked aircraft. Aircraft have curved canopies and class-specific wings, tails and rotor arrangements. Ordnance has family silhouettes, seeker/radome zones, fins, boosters, torpedo propellers and gun mounts.

The air-operations expansion adds 18 dedicated platform silhouettes and 12 weapon models. Charles de Gaulle has a compact angled flight deck. America has a straight STOVL deck, Juan Carlos I has a ski jump and Mistral has helicopter landing spots. The smaller combatants retain their different mast, gun and deckhouse arrangements, while Suffren and Gotland have X-shaped stern controls. The aircraft set includes separate Harrier, Typhoon, Gripen, F-16, Atlantic 2, Su-34, Panther and Hawkeye shapes. The Panther has an open enclosed tail rotor; the missile additions include the external ramjet ducts on Meteor and Kh-31. These are visual recognition cues at game scale, not dimensionally authoritative reference material.

The earlier recognition geometry is in `tools/blender/build_platform_art.py`. Its additional geometry, materials, colour renders, thumbnails and GLB export are in `tools/blender/build_presentation_assets.py`. Revised models listed below are maintained in `tools/art/`; rebuilding them with the older Blender builders would overwrite their improvements. Blender is an authoring dependency only. The committed assets load directly in Godot and the exported web game.

```sh
blender --background --python-exit-code 1 --python tools/blender/build_presentation_assets.py --
# Regenerate one model, or just the lightweight thumbnails:
blender --background --python-exit-code 1 --python tools/blender/build_presentation_assets.py -- usn_ddg_burke_iii
blender --background --python-exit-code 1 --python tools/blender/build_presentation_assets.py -- --thumbs
godot --headless --path . --editor --import --quit
```

The pipeline was verified with Blender 5.2.1 and Godot 4.7.2. `ModelStage` uses a single visible SubViewport, simple studio lighting and a low-resolution procedural reflection sky. It stops viewport updates when hidden. Lists use thumbnails instead of loading all full-resolution portraits. The largest current model is under 24,000 triangles; the asset test limits each model to 20 material surfaces.

## Shore air stations

`tools/art/build_airfields.py` builds two fictional, reusable layouts for the modern and Cold War rosters. They share a runway footprint and differ in their buildings and aprons. Neither models a particular installation. Lights and paint are part of the model. The live view adds pavement wear and fades the lights in daylight. Terrain under each site is fitted by the viewer at runtime.

```sh
models="shore_air_station cw90_airfield"
python3 tools/art/build_models.py $models
godot --headless --path . --import --quit
xvfb-run -a godot --audio-driver Dummy --path . --script tools/art/render_assets.gd -- $models
godot --headless --path . --import --quit
```

## Escort models and observer markings

`tools/art/build_escorts.py` builds both Arleigh Burke variants, both Ticonderoga entries and the 1990 Oliver Hazard Perry and Spruance. The two destroyers have different bridges, roof details and masts. The meshes include a curved shell with a rising bow, a glazed wheelhouse, side boats, lifelines, deck markings and a hangar. The builder records a waterline, bow tangent and flagstaff point in the render manifest. The bake step converts these to model space constants for the observer. Older ships without a recorded waterline still use the height-based fit.

The 3D observer paints an individual number only on an owned ship with a numbered callsign and a marked hull. It flies a wind-driven ensign on the focused ship. The class gallery remains unnumbered. These details are presentation only.

```sh
models="usn_ddg_arleigh_burke_iia usn_ddg_burke_iii usn_cg_ticonderoga"
python3 tools/art/build_models.py $models
godot --headless --path . --import --quit
xvfb-run -a godot --audio-driver Dummy --path . --script tools/art/render_assets.gd -- $models
godot --headless --path . --import --quit
godot --headless --path . --script tools/art/bake_light_points.gd
```

## Allied escorts

`tools/art/build_allied_escorts.py` builds the allied warships on the same shell and fittings as the escorts above. Their superstructure runs out to the ship's side, so `Block` lofts a sloping house with clipped corners and tells each door, louvre and window where the side stands at its height. Rebuild a ship with the steps above, then run `bake_hull_shade.py <id>` and `bake_deck_masks.py` and import once more. `tests/test_review_hulls.gd` measures the painted number, ensign staff, landing spot and deck cameras against the imported mesh.

## Fleet hulls

The Coast Guard cutter, two auxiliary ships and two period research craft are built in `tools/art/build_maritime.py`. The cutter shares its vector lettering with the aircraft in `build_livery.py`. The bow number comes from the friendly callsign at runtime. Flight decks, bridge positions and ensigns use the same export transform as the hull.

The eight exteriors in `tools/art/build_fleet_hulls.py` share the existing pipeline. The three hulls of Independence have separate outlines. Wasp has two outboard lifts. The paired dock ships share their lower hull and differ above the working deck. The boat models have separate sails, deck fittings and profiles. Use the import, render, import and light steps above with the following list.

```sh
models="usn_lhd_wasp usn_lsd_whidbey_island usn_lsd_harpers_ferry usn_lcs_independence usn_lcs_freedom usn_ddg_zumwalt usn_sub_los_angeles cw90_sturgeon"
```

## Harrier II Plus

`tools/art/build_strike_air.py` builds the AV-8B+. Each of its two `JetVectorPivot` nodes carries a pair of outlets. Forward is +X, so positive Z rotation in the observer swings the aft-facing openings down. The gear has four hinges for the centreline nose and main wheels and two outriggers. Run `python3 tools/art/check_airframes.py` to check all four ducts, their moving inserts and their full sweep above the tyre plane.

## Z-series helicopters

`build_shipboard_rotors.py` houses the Z-18 and Z-20F. The Z-9C shares the Dauphin family constructor in `build_rescue_air.py`. Keep its eleven-blade tail fan inside the open rim. The main rotors use four, five and six blades on the Z-9C, Z-20F and Z-18 respectively. Check both the meshes and their in-flight sweeps when changing the models.

## Shipboard helicopters

`tools/art/build_shipboard_rotors.py` builds the Sea King, SH-60K and Kamov family. The lower and upper Kamov heads have their own pivots on one shaft. Each carries a three-blade sweep. Never add a third disc at the centre. Preserve the offset of the Sea King’s fixed tailwheel when adjusting the moving main trucks. The SH-60K has a canted tail rotor.

`python3 tools/art/check_airframes.py` checks tip count, spacing, counter-rotation and tyre contact heights. The pose tests check each assembly in motion, on pause and during recovery.

## Patrol and early warning aircraft

`tools/art/build_patrol_air.py` builds the Atlantique 2, Il-38N, P-1, KJ-500 and Y-8Q. The two Shaanxi models share a wing and engine layout. Check the KJ-500’s fixed disc, its tail fins and the Y-8Q’s long boom in Profile. Keep the disc stationary when the six-bladed propellers turn. The Atlantique and Ilyushin have four-bladed propellers. The P-1 has four jets and a red disc on each outer wing. Check the curved rudder joints and tail markings from both sides.

Run `python3 tools/art/check_airframes.py` after rebuilding. The checks cover the engine mounts, propellers, wheel clearance and retractable undercarriages. Update the portrait sets and light positions after a geometry change.

## Uncrewed aircraft

`tools/art/build_uncrewed.py` supplies eight airframes. Use `build_models.py`, import, render the four pictures per airframe and bake lights again after geometry changes. Check the nose or pusher propeller position in Plan and watch both helicopter rotors turn in the observer. A single rotor uses the number of blades recorded in `WorldScene._rotor_blur`. Multiple rotors carry individual sweeps on their hubs. The silhouette bake samples the moving parts about the same axes used in flight.

## Lightning II

`tools/art/build_lightning.py` generates all five aircraft from shared body sections. The F-35A has a small refuelling door. The F-35C gets a wider wing, fold seams and twin nose wheels. The Marine, British and Japanese F-35Bs have separate markings and moving parts. The fan turns below a hinged door and the single exhaust swivels with its light. The camera outline includes the door as it opens. Deck motion belongs to the observer and never changes the unit's altitude, flight path or timing.

Use `tools/art/rebuild_air_subs.sh` for the complete family. Run `python3 tools/art/check_airframes.py` to check wheels and mounts.

## Air Force runway aircraft

`tools/art/build_air_force.py` builds the four-engine E-3 with a striped dome and the two-seat F-15EX. The dome turns on its own pivot at the observer's animation speed. Parking or pausing stops it. Its movement conveys no information about emissions.

```sh
models="usaf_aew_e3 usaf_fighter_f15ex usaf_fighter_f35a"
python3 tools/art/build_models.py $models
python3 tools/art/check_airframes.py
godot --headless --path . --import --quit
xvfb-run -a godot --audio-driver Dummy --path . --script tools/art/render_assets.gd -- $models
godot --headless --path . --import --quit
godot --headless --path . --script tools/art/bake_light_points.gd
```

## Passenger jets

`tools/art/build_shuttle_air.py` builds the C-9A, C-9B, C-37A and C-37B with the same original airfoil and landing gear helpers as the cargo aircraft. The C-9 series has a dark or blue cabin stripe. The C-37s have upturned tips and oval windows. The art uses simplified service lettering and colours. See the [public identity sources](../DATA_SOURCES.md#passenger-aircraft).

Run the build, import, light bake and portrait steps with `cw90_c9a cw90_c9b usaf_c37a usn_c37b`. The plan textures use a 384-pixel import limit. `python3 tools/art/check_airframes.py` checks that each aft mount reaches the cabin and meets a single engine, and that no two mounts support the same pod.

## Maritime support aircraft

`tools/art/build_rescue_air.py` builds `usaf_hh60w`, `uscg_mh60t`, `uscg_mh65e`, `usmc_ch53k` and `usmc_kc130j`. Use the model, import, render and light steps above with those IDs. Set `process/size_limit=384` on a new plan texture before the final import. The observer rotates a `TailRotorPivotFlat` around local Z. A conventional `TailRotorPivot` keeps the inclined axis. The Dolphin's tail opening is part of the mesh.

## Pacific Lifeline

The two submarine classes and five surface ships in `tools/art/build_lifeline_ships.py` include distinct underwater silhouettes, a twin-hull fast transport and a sea base with a raised flight deck. The transports and three Osprey variants are in `tools/art/build_lifeline_air.py`. Each Osprey wingtip uses two pivots with a shared origin. The pod tilts as the aircraft accelerates and the rotor turns about the tilted axis. The viewer and the recognition cards use the parked pose.

```sh
models="usn_sub_ohio usn_sub_seawolf usn_lcc_blue_ridge usns_take_lewis_clark usaf_c130j30 usaf_c5m usaf_kc135r usn_c40a usaf_c17a usaf_kc46a usn_cmv22b usn_esb_puller usns_epf_spearhead usns_tao_john_lewis"
python3 tools/art/build_models.py $models
godot --headless --path . --import --quit
xvfb-run -a godot --audio-driver Dummy --path . --script tools/art/render_assets.gd -- $models
godot --headless --path . --import --quit
```

## Support ships and transports

`tools/art/build_polar.py` builds the icebreakers. The bow stripes follow the hull stations. Each deck has its own landing surface, lights and camera positions, including the elevated forward pad on Storis. The HH-65A and MH-65E share the Dolphin geometry in `tools/art/build_rescue_air.py` with separate liveries.

`tools/art/build_deep_sea.py` builds the four research and rescue models and records two work lights on each submersible. These points are transformed with the rest of the mesh at export. The observer uses the same locations for the lenses and the light scattered by the water. The stern gantry, open well and twin hulls use actual geometry.

The 1990 relief aircraft, C-27J and LC-130H come from `tools/art/build_relief_air.py`. The polar variant has three hinged skis. The Sea Knight turns its two rotors in opposite directions.

`tools/art/build_transport_gear.py` groups visible wheels by hinge. Row sizes run from front to back. Each group moves as a unit. The observer uses the shape of each group to put a soft shadow on the apron or strip, including the last seconds before touchdown. The shapes, colour schemes and hinge motion are artistic approximations.

Run `python3 tools/art/check_airframes.py` to check engine attachments and landing gear before the exporter merges surfaces. It checks wheel groups, ground contact, attachment to the airframe, clearance from skis and adjacent tyres, and lettering across doors or windows. Run `tests/test_aircraft_pose.gd` and `tests/test_airfield_activity.gd` for motion and placement in Godot. The latter also checks the uploaded graphics buffer when a display is available.

Visual references for the wheel groups include the [Travis museum C-5](https://www.travisafbaviationmuseum.org/c-5a), [Galaxy photographs](https://theaviationist.com/2012/11/19/galaxy-gear/), [C-17](https://www.theaviationzone.com/boeing-c-17-globemaster-iii) and [KC-135](https://www.108thwing.ang.af.mil/About-Us/Fact-Sheets/Display/Article/438073/kc-135-stratotanker-fun-facts/). See also the [DC-10](https://www.aircraftrecognitionguide.com/mcdonnell-douglas-dc-10-md-11), [Starlifter](https://www.aircraftrecognitionguide.com/lockheed-c-141-starlifter) and [CN235](https://www.aircraftrecognitionguide.com/cn235-c295) photo guides. All meshes are original.

The San Antonio-class transport dock and Mercy-class hospital ship are built in `tools/art/build_support_ships.py`. The C-2A Greyhound and Coast Guard HC-130J use `tools/art/build_transport_planes.py`. Each aircraft groups its propeller blades around the engine shafts. Recognition and the 2D art show the parked blades. The live view turns each propeller with the mission clock.

Regenerate these four with the existing Python and Godot pipeline:

```sh
python3 tools/art/build_models.py usn_lpd_san_antonio usns_ah_mercy usn_transport_c2a uscg_hc130j
godot --headless --path . --import --quit
xvfb-run -a godot --audio-driver Dummy --path . --script tools/art/render_assets.gd -- usn_lpd_san_antonio usns_ah_mercy usn_transport_c2a uscg_hc130j
godot --headless --path . --import --quit
```

## Virginia, F-14A and Seahawk (December 2026)

The Virginia, F-14A and Seahawk come from `tools/art/build_air_subs.py` and are included in `tools/art/rebuild_air_subs.sh`. Keep the original pivot names when editing the moving parts. The game looks them up once when it prepares each model.

Run `tools/observer_gallery.gd` as described in [DEVELOPING.md](../DEVELOPING.md) to check the actual 3D pane. The gallery covers the orbit, dive, return to the surface, banked flight and rotor clearance. It uses the same models, clock and shaders as the player.

## Aircraft and submarines (2 October 2026)

`tools/art/build_air_subs.py` supplies shared mesh helpers and builders for aircraft and submarines.
The registry in `tools/art/build_models.py` selects the final builder for each model. Aircraft use elliptical body sections, tapered airfoil sections, framed canopies,
recessed intakes and open exhaust lips. The F-35C retains its wider carrier wing, the Tomcat its wing
glove and swept flight pose, the delta fighters their canards, and the S-3 its T-tail. Patrol aircraft
have curved cockpit glazing; E-2C and E-2D show four- and eight-blade propellers respectively.

Submarines have rounded sonar bows, faired sails, class-specific hull proportions, bow or sail planes,
cruciform or X stern controls, and open pump-jet shrouds or exposed screws. The Virginia, Astute and
Kilo families no longer inherit another class's sail planes. Retracted mast heads and a clean flight
pose avoid implying current sensor or weapon state. `submarine_coating` is a dark matte material with
its matching shared world-view finish. Small fittings and poses remain illustrative; geometry does
not change detection, loadouts, performance, or the held-report visibility rules.

Regenerate models, portraits, thumbnails, profiles and plans together:

```sh
tools/art/rebuild_air_subs.sh
```

The script requires Python with numpy/trimesh/Pillow, Godot 4.7.2 and Xvfb. Set `GODOT` to select the
engine. It imports before rendering and copies the Iranian Kilo **after** its donor renders are refreshed. Preserve each plan texture's 384-pixel import limit. The render sidecar marks the revised models with `recognition_revision`. The Reference playtest opens each tagged model and checks framing in three-quarter, profile, plan and front views.

The November revisions add the MH-60R and Tu-142 to the aircraft builder. The trawler now uses the civilian builder above. Maud has a dedicated hull in `tools/art/build_models.py`. Each produces a GLB shared by Reference and the live view, plus a matching portrait, thumbnail, profile and plan.

## Blender-free pipeline (2027 theatre catalogue)

The 45 platforms and 43 weapons of `data/theatres_2027_manifest.json` were built without Blender.
`tools/art/build_models.py` (Python 3.11, `trimesh`, `numpy`) ports the recognition vocabulary of the
Blender scripts (hull loft, deckhouses, masts, arrays, VLS grids, guns, canisters, fuselages, wings,
rotors, the revolve-profile ordnance) to numpy meshes, splits the hull into the same paint / non-skid /
antifouling / boot-topping finishes, merges parts by material and pivot, and writes
each GLB centred with its longest dimension normalised to ten units. The builder enforces a ceiling of
20 surfaces and 25,000 triangles per model. Fixed sites (domain `land`) are a compact installation on a
flat earth base with launchers in revetments, roads and a radar mast, so their plan reads as an
installation rather than a hull. Ordnance uses six family silhouettes chosen from the spec's type, range
band, speed band and launch profile; they are gallery icons, not dimensional data. The Iranian Kilo reuses
the Project 877 geometry and renders.

`tools/art/render_assets.gd` renders the pictures in Godot itself (it needs a GL context, hence Xvfb):
each GLB is placed in a transparent SubViewport with the `ModelStage` environment plus three suns that
reproduce the studio of the Blender renders, framed with the same camera directions, the 1.16 beauty
margin and the 1.10 plan margin (bow to the right, port at the top). The profile is drawn from a grey
pass, a normal pass and a depth pass: `tools/art/compose_renders.py` (Pillow, numpy) keys out the sea
plane so a hull is cut at the waterline sitting at 80% of the image height, adds the white outline on
silhouettes, creases and depth steps, and downsamples every view with a premultiplied Lanczos filter.
`tools/art/render_manifest.json` carries the per-model domain and waterline height from the build to
the renderer. Import changed meshes before rendering. Bake navigation lights from fixed vertices
after the import so the first sight of a model in play needs no geometry scan.

```sh
python3 tools/art/build_models.py                      # or a list of ids
godot --headless --path . --import --quit
godot --headless --path . --script tools/art/bake_light_points.gd
xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --script tools/art/render_assets.gd -- --all-new
godot --headless --path . --import --quit
```

`render_assets.gd` also accepts ids, `--out=<dir>` to write elsewhere and `--keep-raw`; the raw passes
land in `user://art_raw`. The pipeline was verified with Godot 4.7.2 (GL Compatibility, llvmpipe under
Xvfb), trimesh 5.1 and Pillow.

## Flat-tops (M28)

The seven flat-tops that sail in the operations (Nimitz, Ford, the 1990 Nimitz, Queen Elizabeth, Charles
de Gaulle, America and Mistral) came from the Blender pipeline as a slab of hull under a slab of deck and
are rebuilt in the Blender-free pipeline by `tools/art/build_flattops.py`, which `build_models.py`
registers. One `FlatTop` class lofts a flared hull up to an overhanging flight deck with a thick gallery
edge and catwalks along the sides; the deck outline is given per class as (station, half-breadth) pairs,
so an angled deck, a port sponson or a ski-jump bow is data. On it: deck-edge lifts let into the deck
edge over dark hangar openings in the hull, weapons sponsons (Phalanx, RAM, box launchers), the landing
area's edge lines and dashed centreline, catapult tracks, helicopter spots, and islands in tiers with
glazed bridges, masts and radars; the Nimitz's tripod mast, the Ford's island further aft with its flat
arrays, Queen Elizabeth's two islands. The deck parks use new parked shapes (Super Hornet, Tomcat with
its wings swept back, Hawkeye, Rafale, a naval helicopter) beside the pipeline's Lightning. Concave deck
outlines are ear-clipped (`slab`), since `Model.plate` fans from the first corner and only suits convex
ones. Every model stays under 15,000 triangles and 13 surfaces.

## Northern Passage escorts

The three original models in `tools/art/build_northern_escorts.py` share the escort hull loft. Recognise Fridtjof Nansen by its square array tower and raised flight control cabin, Admiral Gorshkov by the tapered spire and broad exhaust casing, and Steregushchiy by its shorter house and round mast cap. The three meshes span 13,156 to 15,432 triangles with 14 material surfaces apiece.

The render manifest supplies three camera positions, a landing centre, lamps, the hull lettering plane and the ensign attachment for each class. The observer can display an own ship’s pennant from a callsign ending in **(F 311)** for the Norwegian frigate or **(417)** for a Russian escort. The flags are drawn in the cloth shader, including the split fly on the 16 by 27 Norwegian naval ensign. The editor and the gallery use the unmarked class art.

```sh
models="rnon_ffg_fridtjof_nansen rfn_ffg_admiral_gorshkov rfn_fsg_steregushchiy"
python3 tools/art/build_models.py $models
python3 tools/art/bake_deck_masks.py
godot --headless --path . --import --quit
xvfb-run -a godot --audio-driver Dummy --path . --script tools/art/render_assets.gd -- $models
godot --headless --path . --import --quit
godot --headless --path . --script tools/art/bake_light_points.gd
python3 tools/art/bake_deck_masks.py --check
```

## How the world view dresses a model

The GLBs keep their flat, named PBR colours, which the gallery and the renders use as authored. The
world view's model pool hands each instance to `WorldMaterials.dress`, which swaps every named surface
for a shared ShaderMaterial on `scripts/ui/world_hull.gdshader`: the navy's paint, plating seams, grime
and rust, a wet waterline with foam that follows the swell, and a hemisphere of sky and sea light in
place of the environment's flat ambient. A new material name needs a row in `WorldMaterials.TABLE` or
it keeps its authored look in the world view.

## Fonts and licences

Every font is a permissively licensed family, subset to Latin, Latin-1 and Latin Extended-A plus the
punctuation, arrows, geometric shapes and dingbats the interface draws (`pyftsubset`, hinting dropped;
Godot hints at runtime). Licence files sit beside the fonts in `fonts/`.

| File | Family | Used for | Licence | Source |
|---|---|---|---|---|
| `DejaVuSans-Bold.ttf` | DejaVu Sans Bold | the data face: data display, chart readouts, track numbers, table figures | Bitstream Vera licence with the DejaVu changes in the public domain (`DejaVu-LICENSE.txt`); the subset keeps the DejaVu name, which the licence allows (it restricts only the names "Bitstream" and "Vera") | npm `dejavu-fonts-ttf` 2.37.3 |
| `DejaVuSansCondensed.ttf` | DejaVu Sans Condensed | mission summaries and briefing text | as above | DejaVu 2.37 |
| `DejaVuSansCondensed-Bold.ttf` | DejaVu Sans Condensed Bold | the interface face: dialogs, menus, lists, buttons, briefings | as above | as above |
| `BarlowSemiCondensed-BlackItalic.ttf` | Barlow Semi Condensed Black Italic | the wordmark, NAVAL FLEET COMMAND | SIL Open Font License 1.1, no Reserved Font Name (`Barlow-OFL.txt`) | [google/fonts](https://github.com/google/fonts/tree/main/ofl/barlowsemicondensed) |
| `BarlowCondensed-ExtraBoldItalic.ttf` | Barlow Condensed ExtraBold Italic | yellow front-end captions, the big menu buttons, dialog titles | as above | [google/fonts](https://github.com/google/fonts/tree/main/ofl/barlowcondensed) |

The web page under `docs/` keeps its own woff2 copies of Barlow Condensed and IBM Plex with their
licences in `docs/fonts/`; the game no longer ships Plex.

## Front-end backdrop

`ui/frontend_backdrop.jpg` (1600 x 900) is rendered from the game's own 3D world, not painted or
photographed: `tools/art/render_backdrop.gd` loads a scenario, poses the player's task group in a
close formation, sets the sun a few degrees above the evening horizon, renders the WorldView pane at
full window, then darkens, softly blurs and vignettes it. Regenerate with

```
xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1600x900 \
    --script tools/art/render_backdrop.gd -- --scenario=res://data/scenarios/aegis_bastion.json \
    "--subject=USS Truxtun (DDG 103)" --spacing=0.2 --sun-side=22 --range=1.25 --pitch=4
godot --headless --path . --import --quit
```

## Command audio

See [audio/README.md](audio/README.md) for the bundled crew performances, authored effects,
licensing, processing and reproducible build instructions. No model weights are shipped.
