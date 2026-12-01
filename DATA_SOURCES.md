# Current source review

See [M23 2027 theatres ledger](docs/THEATRES_2027.md) for the PLAN, Japanese, Iranian, Russian coastal and civilian records, [M21 Cold War 1990 sources and model limits](docs/COLD_WAR_1990.md), [M20 aviation and fleet catalogue](docs/AVIATION_ROSTER_M20.md), M18 sea floor, acoustics and damage notes and [M16 source ledger and fidelity limits](docs/REALISM_M16.md). The milestone entries below are historical; later ledgers supersede conflicting fit and coastline claims.

# Data Sources

Concise source log for real platforms/weapons/sensors in `data/`. Research only what the current
milestone needs. Uncertain performance values are tagged `GAMEPLAY_ESTIMATE` in data files and are
tuning parameters, not claimed real-world measurements.

## Support ships and transports

San Antonio’s twin enclosed masts and aft flight deck represent the early ships of the class. Mercy’s tanker hull, white paint and hospital markings follow the Navy’s photographs. [San Antonio-class transport docks](https://www.navy.mil/Resources/Fact-Files/Display-FactFiles/Article/2222713/amphibious-transport-dock-lpd/) · [USNS Mercy](https://www.msc.usff.navy.mil/ships/mercy/)

The C-2A’s high wing and four tail fins and the HC-130J’s four propellers and Coast Guard livery are visual recognition features. All four models use original geometry. The editor offers these unarmed fits for fictional modern exercises. Deck capacity, flight times and movement are game estimates. [C-2A Greyhound](https://www.usna.edu/NavalAviation/FixedWingAircraft/C2A_Greyhound.php) · [Coast Guard HC-130J](https://www.dcms.uscg.mil/Our-Organization/Assistant-Commandant-for-Acquisitions-CG-9/Programs/Air-Programs/LRS-HC-130J/)

## Command Watch presentation and patrols — 30 September 2026

M32's command-screen direction follows the user's supplied Fleet Command reference notes. All three revised escort models are original procedural geometry in `tools/art/build_models.py`; their proportions and fittings are visual recognition approximations. They do not revise the platform, weapon or sensor performance catalogue. The chart continues to use the existing sourced coastline, elevation and depth data under a new shared palette.

The repeating patrol is a gameplay task, not an operational planning tool. Its minimum one-nautical-mile leg is a **GAMEPLAY_ESTIMATE** usability constraint. Faster platforms require a larger leg derived from the simulation's own speed, turn rate and arrival tolerance. Fuel burn, radar/sonar detection, deck cycles, sea-room constraints and uncertain tracks use the established simulation; patrol assignment gives no detection or combat bonus.


## Source priority
1. Official navy / MoD material  2. Manufacturer docs  3. Government reports
4. Reputable defense references  5. Quality secondary sources

## Platforms (M1: dimensions, displacement, speed band only)
| id | Public figures used | Source class | Gameplay estimates |
|---|---|---|---|
| usn_ddg_arleigh_burke_iia | ~155 m, ~9,200 t, 30+ kn | US Navy fact file; public references | cruise 18 kn, turn 3°/s, accel 0.25 kn/s |
| rnon_ffg_fridtjof_nansen | ~134 m, ~5,290 t, 26 kn | Norwegian Armed Forces; public references | cruise 16, turn 3, accel 0.22 |
| rfn_ffg_admiral_gorshkov | ~135 m, ~5,400 t full, ~29 kn | Public defense references | cruise 14, turn 3, accel 0.22 |
| rfn_fsg_steregushchiy | ~104.5 m, ~2,200 t, 27 kn | Public defense references | cruise 14, turn 3.5, accel 0.25 |

Hull callsigns in scenarios use real, publicly listed ship names; engagements are fictional.

## Sensors (M2: designation and role only; all ranges/heights are GAMEPLAY_ESTIMATE)
| id | System | Fitted to | Game values |
|---|---|---|---|
| an_spy_1d_v | AN/SPY-1D(V) | Arleigh Burke IIA | surface 40 nm (horizon-capped ~22), air 200, antenna 20 m |
| an_spy_1f | AN/SPY-1F | Fridtjof Nansen | surface 35, air 150, antenna 18 m |
| poliment_5p20 | Poliment 5P-20 | Admiral Gorshkov | surface 35, air 150, antenna 20 m |
| furke_2 | Furke-2 | Steregushchiy | surface 30, air 80, antenna 22 m |

Radar signature factors (1.0 Burke, 0.85 Nansen/Gorshkov, 0.7 Steregushchiy) and mast heights are
gameplay abstractions of publicly discussed shaping, not measured RCS.

## Weapons (M3: family, role and broad public range band only)
Every numeric field in `data/weapons/*.tres` is a GAMEPLAY_ESTIMATE tuning parameter. Guidance is
recorded as an abstraction label; no seeker logic, countermeasure response or engagement doctrine
is modelled.

| id | Family | Carrier | Game values (range nm / speed kn / damage / pk) |
|---|---|---|---|
| rgm_84_harpoon | Harpoon | Arleigh Burke IIA | 70 / 480 / 40 / 0.80 |
| nsm_strike_missile | NSM | Fridtjof Nansen | 100 / 500 / 45 / 0.85 |
| p800_oniks | Oniks | Admiral Gorshkov | 130 / 1100 / 65 / 0.82 |
| kh35_uran | Kh-35 | Steregushchiy | 70 / 480 / 35 / 0.78 |
| mk45_mod4_gun | Mk 45 127 mm | Arleigh Burke IIA | 13 / 1600 / 10 / 0.55 |
| oto_76mm_gun | 76 mm | Nansen, Steregushchiy | 8 / 1600 / 6 / 0.50 |
| a190_100mm_gun | A-190 100 mm | Admiral Gorshkov | 10 / 1600 / 8 / 0.52 |

Health pools (Burke 110, Nansen 85, Gorshkov 90, Steregushchiy 60) are abstract damage capacity
chosen so a frigate takes two to three missile hits, not a displacement or survivability claim.
Loadouts are scenario configuration, not a statement about how any real hull is armed.

## Defensive weapons (M4)
Same discipline as the strike weapons: family and role are public, every number is a
GAMEPLAY_ESTIMATE. No countermeasure logic, fire-control behaviour or engagement doctrine is
modelled; interception is a single probability roll per interceptor.

| id | Family | Carrier | Game values (range nm / speed kn / pk) |
|---|---|---|---|
| sm2_family | Standard Missile | Arleigh Burke IIA | 45 / 2000 / 0.72 |
| essm_family | ESSM | Arleigh Burke IIA, Fridtjof Nansen | 25 / 2400 / 0.78 |
| phalanx_ciws | Phalanx | Arleigh Burke IIA | 1.2 / 3000 / 0.55 |
| redut_family | Poliment-Redut | Admiral Gorshkov, Steregushchiy | 40 / 2000 / 0.70 |
| ak630_ciws | AK-630 | Admiral Gorshkov, Steregushchiy | 2.0 / 2600 / 0.50 |

Interceptor effectiveness was retuned in Milestone 5 (SM-2 0.50, ESSM 0.55, Redut 0.48, Phalanx
0.40, AK-630 0.35) together with engagement allowances, so that a small salvo is usually stopped
but a concentrated one is not. Close-in magazines count engagement bursts, not rounds.
`fire_control_channels` (Burke 6, Nansen 4, Gorshkov 4, Steregushchiy 2) is a gameplay
abstraction of how many simultaneous engagements a ship can guide, not a published figure.

Anti-ship rounds carry three added abstractions: `signature_factor` (how small a radar target the
round is), `altitude_m` (sets the detection horizon, 8-12 m for sea-skimming profiles), and
`soft_kill_resistance`. Decoy counts and effectiveness are per platform. Loadouts are scenario
configuration and are not a claim about how any real hull is fitted. The Fridtjof Nansen is given
no close-in layer deliberately, to create an escort dependency worth playing around.

## Platforms and weapons added in Milestone 6
Same discipline throughout: class names, rough dimensions and role are public; every performance
number is a GAMEPLAY_ESTIMATE tuning parameter.

| id | Class | Nation | Public figures used |
|---|---|---|---|
| dnk_ffg_iver_huitfeldt | Iver Huitfeldt-class frigate | Denmark | ~138.7 m, ~6,645 t, 28 kn |
| deu_fsg_braunschweig | Braunschweig-class corvette (K130) | Germany | ~89 m, ~1,840 t, 26 kn |
| rnon_aux_maud | Maud-class logistics support vessel | Norway | ~183 m, ~27,500 t, 18 kn |
| rfn_fsg_buyan_m | Buyan-M-class corvette (Project 21631) | Russia | ~74 m, ~950 t, 25 kn |
| civ_merchant_bulk | Merchant bulk carrier | Civil | generic commercial hull, not a military platform |

| id | Family | Carrier | Game values (range nm / speed kn / damage / pk) |
|---|---|---|---|
| rbs15_mk3 | RBS-15 | Braunschweig | 85 / 480 / 42 / 0.80 |
| kalibr_asm | Kalibr (anti-ship) | Buyan-M | 110 / 500 / 50 / 0.80 |
| ram_block2 | RAM | Braunschweig | 5 / 2200 / interceptor pk 0.60 |

Sensors added: TRS-3D, APAR/SMART-L suite, Pozitiv-ME1, and a civil navigation radar for merchant
and auxiliary hulls. All ranges are gameplay estimates.

Ship names used in scenarios are real, publicly listed hull names; every situation, engagement and
loadout is fictional.

## Submarines, sonar and torpedoes (Milestone 7)
The same discipline, and it matters more here than anywhere else: real acoustic signatures, diving
depths and sonar detection ranges are not public. Nothing in this section is a claim about any real
platform. Class names, rough dimensions, propulsion type and role are public; every number below is
a tuning parameter chosen to make the game work.

| id | Class | Nation | Public figures used |
|---|---|---|---|
| usn_ssn_virginia | Virginia-class attack submarine | USA | ~115 m, ~7,900 t submerged, "25+ knots" |
| rfn_ssk_kilo | Improved Kilo-class (Project 636.3) | Russia | ~73.8 m, ~3,950 t submerged, ~20 knots submerged |

| id | System | Fitted to | Game values (passive nm / active nm) |
|---|---|---|---|
| an_bqq_10 | AN/BQQ-10 suite | Virginia | 30 / 14 |
| mgk_400em | MGK-400EM suite | Improved Kilo | 22 / 10 |
| an_sqs_53c | AN/SQS-53C hull sonar | Arleigh Burke | 13 / 12 |
| captas_mk2 | CAPTAS Mk2 towed array | Fridtjof Nansen | 24 / 9 |

Passive figures are the range against a noisy surface combatant; against a quiet boat at a crawl
they fall to a few miles, which is the whole point.

| id | Family | Carrier | Game values (range nm / speed kn / damage / pk) |
|---|---|---|---|
| mk48_adcap | Mk 48 family | Virginia | 25 / 55 / 90 / 0.75 |
| ugst_torpedo | UGST family | Improved Kilo | 22 / 50 / 85 / 0.72 |
| mk54_lwt | Mk 54 lightweight torpedo | Fridtjof Nansen | 6 / 40 / 55 / 0.70 |
| rgm_139_vla | Vertical-launch ASROC | Arleigh Burke | 12 / 240 / 55 / 0.68 |

Rocket delivery for the ship-launched weapon is abstracted into its speed rather than modelled as a
separate flight phase. Acoustic signatures, cavitation thresholds, self-noise penalties and target
motion analysis rates are all invented gameplay constants.

## Aviation (Milestone 8)
Class names, rough dimensions, maximum take-off mass, broad speed and altitude bands and role are
public. Endurance, signature, health, deck cycle times and every sensor and weapon value are
GAMEPLAY_ESTIMATE.

| id | Class | Nation | Public figures used |
|---|---|---|---|
| usn_helo_mh60r | MH-60R Seahawk | USA | ~19.8 m, ~10 t MTOW, ASW/ASuW role |
| usn_mpa_p8a | P-8A Poseidon | USA | ~39.5 m, ~85 t MTOW, maritime patrol role |
| rfn_strike_su30sm | Su-30SM | Russia | ~21.9 m, ~34 t MTOW, strike role |
| shore_air_station | none | none | an abstraction, not a real installation |

| id | System | Fitted to | Game values |
|---|---|---|---|
| an_aqs_22 | AN/AQS-22 dipping sonar | MH-60R | passive 38 nm, active 11 nm, hover required |
| an_aps_153 | AN/APS-153 radar | MH-60R | surface 25 nm, air 60 nm |
| an_apy_10 | AN/APY-10 radar | P-8A | surface 120 nm, air 200 nm |
| bars_radar | N011M Bars | Su-30SM | surface 80 nm, air 120 nm |

Sonobuoy sensitivity, count and life are gameplay values. The shore air station is a fixed point
that land-based aircraft fly from; it does not represent any real base and carries no equipment.
Interceptor warheads were given non-zero damage in this milestone so that surface-to-air weapons
can engage aircraft as well as intercept missiles.

## Electronic support (Milestone 9)
System designation and role are public. Gain, bearing accuracy and classification rate are
GAMEPLAY_ESTIMATE, and the generic NATO entry stands in for a modern support suite where the exact
fit differs by ship.

| id | System | Fitted to | Game values |
|---|---|---|---|
| an_slq_32 | AN/SLQ-32 | Arleigh Burke | gain 2.0, bearing 2.0 deg |
| an_alq_240 | AN/ALQ-240 | P-8A | gain 2.2, bearing 1.5 deg |
| mp_405 | MP-405 | Gorshkov, Steregushchiy, Buyan-M | gain 1.8, bearing 2.5 deg |
| nato_esm_suite | generic NATO suite | Nansen, Iver Huitfeldt, Braunschweig | gain 1.9, bearing 2.2 deg |

Gain multiplies the emitter's radar power to give a detection range, then the radio horizon caps
it. Component damage thresholds, formation station offsets and rules-of-engagement behaviour are
all gameplay constructs with no source beyond the design.

## M10 Aegis expansion (2026-09-10)

The sources below establish system names, platform associations and broad roles only. All added numerical values and magazine allocations are GAMEPLAY_ESTIMATE. No BMD, real radar waveform, classified signature, or operational firing doctrine is represented.

- [US Navy Aegis Weapon System](https://www.navy.mil/Resources/Fact-Files/Display-FactFiles/Article/2166739/aegis-weapon-system/): Aegis and SPY-1 association.
- [US Navy Flight III program](https://www.navy.mil/Press-Office/Press-Releases/display-pressreleases/Article/2423252/arleigh-burke-class-destroyer-flight-iii-progressing-on-schedule/): Flight III / AN-SPY-6 association. Its real BMD role is not implemented here.
- [NAVAIR E-2D fact sheet](https://www.navair.navy.mil/sites/g/files/jejdrs536/files/2018-12/E-2D%20Advanced%20Hawkeye%20slick%20sheet.pdf): APY-9 airborne surveillance role.
- [US Navy Super Hornet](https://www.navy.mil/Resources/Fact-Files/Display-FactFiles/Article/2383479/fa-18a-d-hornet-and-fa-18ef-super-hornet-strike-fighter/): fighter platform and AMRAAM/Harpoon weapon families.
- [US Navy AIM-120](https://www.navy.mil/Resources/Fact-Files/Display-FactFiles/Article/2168352/aim-120-advanced-medium-range-air-to-air-missile-amraam/): air-to-air role.
- [US Navy Standard Missile](https://www.navy.mil/Resources/Fact-Files/Display-FactFiles/Article/2169011/standard-missile/): SM-2 and SM-6 air-defence roles.

The Nimitz carrier and its compressed 12-airframe capacity are gameplay abstractions. Carrier Resolute is a fictional callsign. The generic navigation radar is a placeholder for carrier surveillance; it does not model the actual carrier radar suite. All recognition profiles are original schematic vectors, not class-specific blueprints.

## Coastlines (Milestone 12)

Every coastline in `data/scenarios/*.json` is invented. The shapes are stylised fictional geometry
drawn to evoke the water each scenario names — a Baltic archipelago, the Iceland-Faroes gap, the
Norwegian and Kola coasts — and none of it is derived from survey data, charts or any geographic
dataset. Nothing in the game reads a real coordinate: the map is a local nautical-mile grid.

| Scenario | Charted as | Landmasses | Elevations (m) |
|---|---|---|---|
| baltic_sentinel | a southern shore and three low islands | 4 | 40–90 |
| giuk_passage | a coast to the north-west and banks to the south-east | 3 | 310–650 |
| northern_sentry | an island under Andøya, a shore under Severomorsk | 2 | 520–780 |
| arctic_shield | a peninsula carrying both Russian air bases, plus one island | 2 | 300–560 |
| aegis_bastion | one distant cape under the Russian air station | 1 | 460 |
| atlantic_gate | a western approach and an outer skerry | 2 | 210–380 |
| sandbox_m1 | one island, clear of the engagement axis, to experiment against | 1 | 260 |

`north_atlantic_shadow_line` and `northern_shield` are mid-ocean and are charted as open water.

Elevation is one number standing in for a whole landmass, chosen so the masking behaves plausibly
rather than to describe real ground: Baltic islands are low enough to matter only to a masthead,
Norwegian and Icelandic coasts are high enough to hide anything below an aircraft. The three shore
air stations that already existed in `aegis_bastion`, `arctic_shield` and `northern_sentry` are now
inside land, which is what they always implied.

## Milestone 11 additions (designation and broad role only; every number is GAMEPLAY_ESTIMATE)

| id | System / platform | Public figures used | Notes |
|---|---|---|---|
| usn_cg_ticonderoga | Ticonderoga-class cruiser | ~173 m, ~9,800 t, 30+ kn; Aegis BMD role | SM-3 magazine is a gameplay abstraction of the BMD fit |
| usn_ffg_constellation | Constellation-class frigate | ~151 m, ~7,300 t, 26 kn; EASR fit | in service dates are fictional for the scenario year |
| rn_ddg_type45 | Type 45 destroyer | ~152 m, ~8,500 t, 30 kn; SAMPSON, Aster 30 | Harpoon fit is a scenario simplification |
| rfn_cg_slava | Slava-class cruiser | ~186 m, ~11,500 t, 32 kn; Vulkan, Fort | |
| rfn_ddg_udaloy | Udaloy-class destroyer | ~163 m, ~7,900 t, 29 kn | Uran fit reflects the modernised ship |
| rfn_ssn_yasen_m | Yasen-M submarine | ~130 m, ~13,800 t submerged, 31 kn; Kalibr, Oniks/Zircon | acoustic figures are not public and are not claimed |
| usn_ea_ea18g | EA-18G Growler | ~18.3 m; NGJ role | jam range/strength are abstractions |
| rfn_bomber_tu22m3 | Tu-22M3 | ~42.5 m; Kh-22/Kh-32 role | |
| rfn_mpa_tu142 | Tu-142 | ~53 m; long endurance maritime patrol | |
| rfn_strike_mig31k | MiG-31K | ~22.7 m; Kinzhal carrier | |
| rfn_fighter_su35s | Su-35S | ~21.9 m; Irbis-E, R-77 | |
| sm3_family / kinzhal_family / zircon_3m22 / kh32_family / p1000_vulkan / aster30_family / s300f_fort / tomahawk_block_v / r77_family | weapon families | family, role, broad public range band | ballistic and hypersonic behaviour is a profile label with tuning numbers |
| an_spy_1b, an_spy_6_v3, sampson_mfr, an_alq_249, an_alq_218, fregat_mae, zaslon_m, pn_a_leninets, korshun_k, irbis_e, irtysh_amfora | sensors | designation and role | ranges, gains, jam values estimated |

Sea state effects follow the general shape of public open-literature discussion (ambient noise and
sea clutter rise with sea state); the coefficients are game tuning, not measurements.


## M13 corrections and additions

See [docs/REALISM.md](docs/REALISM.md) for the source ledger, variant corrections, new aircraft and ship roles, and limitations. M13 supersedes prior statements suggesting SM-3 can intercept the game’s low-altitude Kinzhal profile.

---

## M15: geography, air wings and drones

### Geography

`tools/scenarios/geography.py` holds the latitude/longitude of every base, port and airfield a
scenario sites forces on, and coarse closed outlines of every coastline the scenario set uses.
Positions are drawn from ordinary public geographic reference — these are the coordinates of
places, not intelligence about them. Outlines are simplified to a few dozen vertices each; they
are at real positions and are not survey data, and no bathymetry, shoreline detail or elevation
model is claimed. Each landmass remains one plateau at one height for line-of-sight masking.

Scenario projection: nautical miles on a local plane about each scenario's anchor, with one
minute of latitude equal to one mile and longitude scaled by the cosine of the anchor latitude.
At a few hundred miles and these latitudes the distortion is well under a mile.

### Ship names, pennant numbers and squadrons

Scenarios use real ship names with their publicly listed pennant or hull numbers, real air bases,
and real squadron designations with their radio callsigns. This is standard naval-wargame
practice for naming pieces. **It carries no claim about where any of these units are, what they
are doing, or what they are capable of.** The conflict, the deployments and the force
compositions are fiction assembled to make a tactical problem.

### New air platforms (M15)

Identity, broad role and configuration family are public. Every performance figure — speed,
endurance, sensor envelope, loadout, signature, deck timing — is a GAMEPLAY_ESTIMATE.

| id | Family | Role as modelled |
|---|---|---|
| usn_uav_mq25 | MQ-25 | Unmanned carrier tanker; unarmed, carries transferable fuel |
| usn_fighter_fa18f | F/A-18F | Two-seat strike fighter, LRASM carrier |
| usn_helo_mh60s | MH-60S | Armed helicopter, no ASW sensors |
| usn_uav_mq8c | MQ-8C | Shipboard unmanned helicopter, radar ISR |
| usn_uas_scaneagle | ScanEagle family | Small shipboard UAS, passive optics only |
| rn_aew_crowsnest | Merlin HM2 (Crowsnest) | Helicopter-borne AEW for a STOVL carrier |
| rn_helo_wildcat | AW159 | Light shipborne helicopter, surface warfare fit |
| nato_helo_nh90_nfh | NH90 NFH | European shipborne ASW helicopter; operator fits differ and are not modelled separately |
| deu_uas_skeldar | Skeldar V-200 | Corvette-launched rotary UAS, passive optics |
| rfn_uav_orion | Orion / Inokhodets | Armed medium-altitude UAV |
| rfn_uav_orlan10 | Orlan-10 | Small tactical UAV, emitter location |
| rfn_aew_ka31 | Ka-31R | Shipborne AEW helicopter |
| rfn_mpa_il38n | Il-38N | Maritime patrol aircraft |

### New weapons (M15)

| id | Family | Game values (range nm / speed kn / damage / pk) |
|---|---|---|
| agm_158c_lrasm | LRASM | 200 / 550 / 70 / 0.80 |
| agm_114_hellfire | Hellfire | 4.5 / 800 / 14 / 0.85 |
| apkws_rocket | APKWS | 3 / 900 / 7 / 0.75 |
| sea_venom | Sea Venom / ANL | 11 / 560 / 26 / 0.80 |
| martlet_lmm | Martlet | 3.5 / 950 / 8 / 0.72 |
| oneway_attack_drone | Generic OWA drone | 350 / 100 / 22 / 0.55 |
| aim9x_air | Sidewinder (air fit) | 12 / 1600 / 25 / 0.70 |

`oneway_attack_drone` is a generic type, not a specific design, and is modelled as a weapon
rather than an aircraft: slow, easy to shoot down, launched in numbers.

### New sensors (M15)

All ranges, gains and classification rates are GAMEPLAY_ESTIMATE. Airborne sets take their
detection horizon from the aircraft's altitude, not the listed antenna height.

`searchwater_2000`, `e801_oko`, `an_zpy_8`, `mq25_eo_ir`, `scaneagle_eo`, `skeldar_eo`,
`orion_sar`, `orlan_eo`, `novella_p38`, `seaspray_7400`, `enr_nh90`, `fits_dipping`,
`mq25_esm`.

## M18: bathymetry and the water column
| Data | Source | Use |
|---|---|---|
| Sea-floor depth | [Natural Earth 1:10m bathymetry](https://www.naturalearthdata.com/downloads/10m-physical-vectors/10m-bathymetry/), v5.1.1, public domain; fetched from the `v5.1.1` tag of `github.com/nvkelso/natural-earth-vector`, SHA-256 per layer in `data/bathymetry/north_atlantic_depth.json` | Interpolated between its 0–5,000 m contours by `tools/scenarios/import_bathymetry.py`; not a navigation chart |
| Layer, shelf and convergence-zone behaviour | Textbook shape from R. J. Urick, *Principles of Underwater Sound*, 3rd ed. (1983) | Every range, loss and threshold is GAMEPLAY_ESTIMATE |
| Per-mission March layer depths | General pattern of winter mixed-layer climatology (e.g. de Boyer Montégut et al., *JGR Oceans*, 2004) | Rounded game estimates, not extracted values |
| Variable-depth and dipping sonar | Public system roles only (CAPTAS family, Sonar 2087, AN/AQS-22, FLASH) | `array_depth_m` and `cz_capable` are GAMEPLAY_ESTIMATE groupings |
| Damage-control shape | Public accounts of USS *Stark* (1987), HMS *Sheffield* (1982), *Moskva* (2022) | Shape only; every rate is GAMEPLAY_ESTIMATE |


## M24: land relief for the chart (27 September 2026)
| Data | Source | Use |
|---|---|---|
| Land heights | GMTED2010 (U.S. Geological Survey), public domain, read through the [AWS Open Data Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) (Tilezen, Terrarium encoding) at zoom 6, where land is GMTED2010 only ([source table](https://github.com/tilezen/joerd/blob/master/docs/data-sources.md)); tile count and SHA-256 in `data/bathymetry/<region>_land.json`. *GMTED2010 terrain data courtesy of the U.S. Geological Survey.* | Resampled onto each region's sea-floor grid by `tools/scenarios/import_relief.py` into a height code and a baked hill-shade; the chart's hypsometric land tint and relief only. Presentation only: grounding, radar horizons and masking still use the scenario coastlines and their per-landmass heights |

## M20 aviation and fleet catalogue (23 September 2026)

The [M20 source ledger](docs/AVIATION_ROSTER_M20.md#source-ledger) records primary sources for 18 new platforms, 12 weapons and 16 sensor resources, including CATOBAR, STOVL and helicopter hosts; land-based fighters; maritime patrol; and the French E-2C. The ledger distinguishes established family identities from fictional scenario fittings and marks every combat-performance number as `GAMEPLAY_ESTIMATE`.

The eight naval hulls are Charles de Gaulle, America, Juan Carlos I, Mistral, Andrea Doria/Horizon, Sachsen, Visby and Admiral Grigorovich. Suffren and Gotland add submarine choices. Aircraft add AV-8B+, Typhoon FGR4, Gripen C, F-16C, Atlantique 2, Su-34, Panther and E-2C. Weapons add Meteor, ASRAAM, IRIS-T, AGM-65E, RBS15F, Kh-31A, Otomat Mk2, naval Mistral, Shtil-1, F21, Torpedo 62 and Torpedo 47.

No future CIWS is granted to Juan Carlos I, no E-2D entry into French service is assumed, no helicopter-only deck operates fixed-wing jets, and no ASW fit is invented for the French Panther. Shared aircraft resources support explicitly fictional coalition detachments. Historical Su-32/Kh-31A export literature supports the family association only, not a current Russian Su-34 loadout.
## Ship fit review (28 September 2026)

Every ship and submarine loadout was checked against the class's public fit. What changed is which
systems a hull carries; every range, hit probability and magazine count remains a GAMEPLAY_ESTIMATE, and
a source establishing that a class carries a weapon does not establish that a particular hull does, or
how many it holds. Counts were chosen inside the published stowage limits where one exists. The
references are secondary or manufacturer sources read on 28 September 2026.

| Hull | Change | Basis |
|---|---|---|
| `usn_ddg_arleigh_burke_iia`, `usn_ddg_burke_iii` | + Tomahawk Block Va x8 | The Navy's destroyer page lists Tomahawk in the Arleigh Burke armament ([SURFLANT](https://www.surflant.usff.navy.mil/Organization/Operational-Forces/Destroyers/Destroyer-Ship-Class-DDG-Info-Page/)). Two of the 16 Burkes in the game's operations (one each in Gulf and Spratly) already had this fit patched in by hand; the other 14 had no reach past their gun. No Harpoon, as before |
| `usn_ssn_virginia` | + Tomahawk x12; `vls_cells` 12 | Block III and IV carry twelve payload-tube cells and 25 tube-launched weapons ([Virginia class](https://en.wikipedia.org/wiki/Virginia-class_submarine)). Sub-launched Harpoon is not loaded |
| `rn_ssn_astute` | + Tomahawk x12 (with 24 Spearfish) | Six tubes, stowage for up to 38 weapons, Tomahawk and Spearfish ([Astute class](https://en.wikipedia.org/wiki/Astute-class_submarine)). The fielded Tomahawk block is not asserted; the game has one Tomahawk family |
| `rfn_ssk_kilo` (Project 636.3) | + Kalibr x4 (with 14 torpedoes) | Project 636 and 636.3 can carry four Kalibr through two of six tubes ([Kilo class](https://en.wikipedia.org/wiki/Kilo-class_submarine)). The Project 877 boats, Russian and Iranian, carry no missile and are unchanged |
| `fra_ssn_suffren` | F21 20 -> 16, + SM39 Exocet x4 (new weapon) | Four tubes and twenty racks for F21, MdCN and SM39 Mod 2; SM39 and MdCN have both been fired from her ([MBDA](https://www.mbda-systems.com/exocet-sm39-and-mdcn-firings-new-french-submarine-suffren), [Suffren class](https://en.wikipedia.org/wiki/Suffren-class_submarine)). MdCN, mines and special forces stay out of this fit |
| `dnk_ffg_iver_huitfeldt` | + Millennium 35 mm CIWS x40 bursts (new weapon), + MU90 x12, Harpoon 8 -> 16 | One 35 mm Millennium CIWS and two twin MU90 launchers are permanent; the StanFlex slots usually carry two eight-cell Harpoon modules and two ESSM modules ([Iver Huitfeldt class](https://en.wikipedia.org/wiki/Iver_Huitfeldt-class_frigate)). Her data had no close-in layer and no torpedo |
| `swe_fsg_visby` | + RBS15 x8 (the Mk3 entry stands for the fielded Mk2) | Eight RBS15 Mk2 in two four-round launchers; Sea Ceptor arrives with a future mid-life upgrade and is not assumed ([Visby class](https://en.wikipedia.org/wiki/Visby-class_corvette)) |

The two new weapons follow the existing conventions. `millennium_35mm` is a `ciws` (range 1.6 nm, close-in
layer, magazine counts bursts) and `sm39_exocet` is an `asm` with the AM39's reach, as the same missile
family. Both have generated models and renders from `tools/art`.

### Reviewed and left as they are

| Hull | Fit in the data | Why it stays |
|---|---|---|
| `rn_cvf_queen_elizabeth` | Phalanx only | Three Phalanx and no missile defence of her own; the 30 mm DS30M is listed "for but not with", and the case for a Sea Ceptor fit is still an argument, not a programme ([Navy Lookout, September 2026](https://www.navylookout.com/a-guide-to-the-queen-elizabeth-class-aircraft-carriers/), [Wikipedia](https://en.wikipedia.org/wiki/Queen_Elizabeth-class_aircraft_carrier)). Her defence is her escorts, which is the tactical point |
| `esp_lhd_juan_carlos_i` | unarmed | Four 20 mm guns, and the game has no mount for one ([SeaForces](https://www.seaforces.org/marint/Spanish-Navy/Amphibious-Ship/L-61-SPS-Juan-Carlos-I.htm)). Not used in any operation |
| `rn_ffg_type26` | no anti-ship missile | Twenty-four strike-length cells can take Tomahawk, but the anti-ship weapon planned for the class arrives in the early 2030s ([TWZ](https://www.twz.com/sea/stratus-stealthy-cruise-missile-confirmed-for-uks-type-26-frigates)). Not used in any operation |
| `rnon_ffg_fridtjof_nansen` | no close-in weapon | Deliberate since M4 |
| `rfn_ddg_udaloy`, `cw90_udaloy` | no anti-ship missile, 6.5-7 nm SAM | The Project 1155 fit is an ASW ship |
| `fra_lhd_mistral`, `deu_fsg_braunschweig`, `jmsdf_ffm_mogami`, `pla_fsg_type056a` | point-defence missiles only | Their class fits are point-defence missiles |

`tests/test_fits.gd` pins each of these decisions, so a later change has to say why.

## Deep strike and torpedo defence (28 September 2026, later the same day)

This supersedes the Suffren row above: MdCN is now in her fit. As before, a source that establishes a
class carries a system does not establish how many rounds a hull holds; counts, ranges and effectiveness
are GAMEPLAY_ESTIMATE. Read on 28 September 2026.

| Record | What it is in the game | Basis |
|---|---|---|
| `mdcn` (new weapon) | Land-attack cruise missile, `target_types` land only, 540 nm, subsonic, low-flying | Operational on the Aquitaine-class FREMMs from 2017 in Sylver A70 cells, and on Suffren from her torpedo tubes in a hydrodynamic capsule ([MdCN](https://en.wikipedia.org/wiki/MdCN)); Suffren fired one on 20 October 2020 ([MBDA](https://www.mbda-systems.com/exocet-sm39-and-mdcn-firings-new-french-submarine-suffren)). Range: "up to 1,000 km", production restarted in 2026 after a halt in 2021, fired operationally only in 2018 ([Defence Blog, 5 May 2026](https://defence-blog.com/france-resumes-production-of-1000-km-range-naval-cruise-missile), after *Le Parisien*). Wikipedia gives 1,400 km ship-launched and 1,000 km submarine-launched; the official line is "several hundred kilometres". The game takes 1,000 km (540 nm) for both, the figure the more recent source gives |
| `fra_ffg_fremm` | + MdCN x8 | Sixteen A70 cells, half loaded: the national stock is small and was not being replenished until 2026 (above) |
| `fra_ssn_suffren` | F21 16 -> 12, + MdCN x4 (SM39 x4 kept) | Twenty racks for F21, SM39 and MdCN (above) |
| Torpedo countermeasures (new platform fields) | `torpedo_decoy`, `towed_torpedo_decoy`, `torpedo_decoy_count`, `torpedo_decoy_effectiveness` | See the rows below; chaff no longer seduces a torpedo |
| AN/SLQ-25 Nixie: Burke IIA and III, Ticonderoga, Nimitz, Ford, America; the 1990 Perry, Spruance, Ticonderoga and Nimitz | Towed, never runs out, one try per torpedo | A towed electro-acoustic decoy used on U.S. and allied warships, able to defeat wake-, acoustic- and wire-guided torpedoes ([AN/SLQ-25 Nixie](https://en.wikipedia.org/wiki/SLQ-25_Nixie), [FAS](https://man.fas.org/dod-101/sys/ship/weaps/an-slq-25.htm)); listed in the Arleigh Burke fit ([USS Arleigh Burke](https://en.wikipedia.org/wiki/USS_Arleigh_Burke)). The carriers' anti-torpedo torpedo (CAT) was a prototype and is not modelled ([DOT&E FY2018](https://www.dote.osd.mil/Portals/97/pub/reports/FY2018/navy/2018sstd_tws_cat.pdf)) |
| Sonar 2170 SSTD: Type 45, Type 26 | Towed, plus 16 expendable acoustic decoys | In Royal Navy service since 2004: a towed acoustic countermeasure and two launchers with sixteen expendable devices, replacing Nixie on RN warships ([SSTD](https://en.wikipedia.org/wiki/SSTD)) |
| CANTO: FREMM (10), Suffren (8) | Expendable acoustic decoys | A confusion and dilution countermeasure for surface ships and submarines in French Navy service ([Naval Group](https://www.naval-group.com/en/underwater-weapons), [Naval News, 28 February 2023](https://www.navalnews.com/event-news/navdex-2023/2023/02/naval-group-to-provide-canto-anti-torpedo-decoy-and-mu90-torpedoes-to-uae-navy)). Which French hulls carry it is not established hull by hull; the FREMM and Suffren fits are assumed |
| `paket_nk` (new weapon) on `rfn_ffg_admiral_gorshkov`, `rfn_fsg_steregushchiy` | One magazine of 8 for both jobs: an ASW torpedo, and an anti-torpedo round fired by `TorpedoDefence` inside 1.6 nm | Project 20380: 2x4 324 mm Paket-NK launchers with MTT torpedoes and M-15 anti-torpedoes ([russianships.info](https://russianships.info/eng/warships/project_20380.htm)); Project 22350: two quadruple launchers and Paket-NK ([Army Recognition](https://www.armyrecognition.com/military-products/navy/frigates/admiral-gorshkov-class-frigate-project-22350)). Both classes had no ASW torpedo in the data before |
| Every submarine | Chaff stock moved to `torpedo_decoy_count`, same count and effectiveness | A submarine's "decoys" were only ever used against torpedoes; they are its countermeasure canisters, now named as such |

Left without a torpedo countermeasure because no public source was found that fits it to the class:
the Norwegian, Danish, German, Italian, Japanese, Chinese, Iranian and Russian (other than Paket-NK) surface
ships, Queen Elizabeth, Charles de Gaulle, Mistral and the Constellation. `tests/test_torpedo_defence.gd`
pins the fits above.

# Cold War 1990 additions

The dated platform identities, historical references, period loadout exclusions and simulation limits for the 1990 operations are recorded in [the Cold War source ledger](docs/COLD_WAR_1990.md). The missions are alternate history. Combat performance and aircraft detachments remain explicitly identified game estimates.

### 1990 strike element, 2 October 2026

| Resource | Source | Game values |
|---|---|---|
| `cw90_a6e` A-6E TRAM Intruder | The ledger's NHHC VA-34 history and squadron table record TRAM as Harpoon-capable and combat Harpoon use in March 1986; the 1990–91 deployment roster lists A-6E ([docs/COLD_WAR_1990.md](docs/COLD_WAR_1990.md)). An A-6E of VA-85 sank a Libyan Nanuchka with Harpoon on 25 March 1986 ([VA-85](https://en.wikipedia.org/wiki/Second_VA-85_(U.S._Navy))). From 1979 the TRAM turret (AN/AAS-33) was paired with the Norden AN/APQ-156 radar ([Grumman A-6 Intruder](https://en.wikipedia.org/wiki/Grumman_A-6_Intruder)) | Speed, endurance, signature and the two-round Harpoon load are GAMEPLAY_ESTIMATE, sized for one stand-off attack. The laser designator, bombs, HARM, SLAM and KA-6D tanking are not represented |
| `cw90_agm84` AGM-84 Harpoon, air launch | AGM-84A is the air-launched member of the Harpoon family, carried by the A-6 ([CSIS Missile Threat, Harpoon](https://missilethreat.csis.org/missile/harpoon/)) | Range, speed, warhead and hit chance copy the period ship round `cw90_harpoon` (65 nm, 480 kn, sea-skimming at 10 m): a conservative GAMEPLAY_ESTIMATE, since published air-launch ranges are longer |
| `cw90_apq156` AN/APQ-156 | Designation as above | Search ranges GAMEPLAY_ESTIMATE, between the Viking's and the Hawkeye's |
| `cw90_fort` S-300F Fort / SA-N-6 | The naval 5V55RM's engagement envelope starts at 25 m ([S-300 missile system](https://en.wikipedia.org/wiki/S-300_missile_system)) | `intercept_min_altitude_m` 25: a sea-skimming Harpoon is engaged only by Slava's Osa-M and AK-630. Measured in the game against an alert, radiating Slava over eight seeds: eight Harpoons (four aircraft) hit in two trials without the floor and in four with it; four Harpoons never hit |

Carrier Watch's detachment is 28 aircraft (12 F-14A+, 4 E-2C, 4 A-6E, 4 S-3A, 4 SH-3H) and a custom fleet's 1990 Nimitz keeps its nine-aircraft default; neither is a complete historical air wing (no Hornet, Prowler or tanker squadrons).


## Fleet workshop and defensive responses (29 September 2026)

- RAM Block 2: [Raytheon's RAM description](https://www.rtx.com/raytheon/what-we-do/sea/ram-missile) identifies passive RF/IR guidance and independent operation after launch. `ram_block2` now uses that guidance label and does not consume an illumination channel. Checked 2026-09-29.
- JASSM-ER: [Lockheed Martin's JASSM history](https://www.lockheedmartin.com/en-us/news/features/history/jassm.html) describes infrared terminal guidance and anti-jam GPS. The catalogue now explicitly represents imaging infrared terminal guidance. Checked 2026-09-29.
- LRASM: [Lockheed Martin's captive-carriage test release](https://news.lockheedmartin.com/2012-07-16-Lockheed-Martin-Successfully-Completes-First-LRASM-Captive-Carriage-Test) identifies the RF sensor, data link and electro-optical terminal identification. The game represents that terminal discrimination with the imaging-IR compatibility band. This is a game abstraction, not a claim about undisclosed seeker logic. Checked 2026-09-29.
- Countermeasure inventory is the existing generic platform stock. Pulse duration, reload, susceptibility, 60/25-second evasion windows, bounded maneuver benefit and Conserve/Balanced/Saturation shot budgets are explicit gameplay estimates. No classified performance is asserted. Unspecified inertial-terminal weapons are not assumed to be flare-susceptible.
- The 1990 opposing-carrier recipe used a period Nimitz as a fictional opposing force because this catalogue lacks a Soviet carrier. Since 30 November 2026 the generated Soviet fleet is led by its own Slava-class cruiser instead (see the catalogue tooling entry at the end of this file). No generated force is presented as a historical order of battle.

## Weapon control and catalogue audit, 29 September 2026

M30's audit and source ledger records the JASSM, Mk 54/VL-ASROC, F-35B, Astute, APR-3 and Orion fit corrections. It separates verified roles from representative payload choices and gameplay estimates. The new bomb and ASW delivery models are abstractions, not certified launch envelopes or combat performance predictions.

## Northern Passage, 30 September 2026

This original fictional 2027 operation reuses the existing Burke Flight IIA, Nansen, Project 22350, Project 20380 and MH-60R catalogue resources and their source ledgers above. It adds no performance claims or real deployment claims. One embarked US helicopter, readiness, magazines, routes, engagement timing, damage and accuracy are scenario/gameplay assumptions. Merchant identities are fictional; the generic bulk carrier retains its existing 15-knot cap.

The route is two water-clear legs of 3 and 5 nautical miles in the shipped Natural Earth Norwegian Sea geography, with a 0.35-mile arrival radius and a 45-minute limit. At 15 knots the nominal eight-mile transit is 32 minutes. The measured game arrival differs because of turn execution, waypoint acceptance and the exit radius; see the M31 validation record. Neither the chart nor this timing is navigational guidance. No proprietary Fleet Command assets, UI images or mission text were added.

## Diesel boats and anti-radiation missiles, 9 November 2026

No primary source was consulted for M40, and none is cited. What is taken as public is general only: that conventional submarines run submerged on a battery whose endurance falls steeply with speed, recharge by snorkelling on diesels, and that the Gotland and Type 039A/B classes carry air-independent plants and Taigei a lithium-ion battery; that the AGM-88, Kh-31P and YJ-91 are air-launched anti-radiation missiles, the YJ-91 derived from the Kh-31P; and that switching a radar off is the classic defence against one. The EA-18G, Su-34 and J-16 fits are fictional scenario allocations and their integration is not verified here.

Every number is a GAMEPLAY_ESTIMATE: the battery hotel, sprint and charge hours, the air-independent hours and speeds, snorkel depth, speed, noise and radar signature, the missiles' ranges, speeds, seeker reach and cone, the 40% emitter-memory chance, the quarter-mile memory radius and the sensor damage of a hit. See the M40 note.

## Sonar baffles, 10 November 2026

No source was consulted for M42. That a hull-mounted sonar has a blind arc astern, and that submarines turn to clear it, is taken as general public knowledge. The 30° half-angle, the 150-second clearing turn of 70° and the fifteen-minute interval are GAMEPLAY_ESTIMATE values, not any navy's practice. See the M42 note.

## Catalogue review: guns, torpedoes, sonars and noise, 22 November 2026

No primary source was consulted. What is taken as public is general only: that a naval shell carries a small fraction of an anti-ship missile's warhead; that a homing torpedo runs out before its seeker is enabled; that Rastrub-B, the Yu-8, VL-ASROC and the Type 07 carry a lightweight torpedo through the air and drop it; that the Type 45, FREMM, Type 26, Nansen, Iver Huitfeldt, Project 22350, Project 20380 and Alvand classes have bow or hull sonars, Udaloy the Polinom suite and Slava a hull set; and that surface ships differ widely in radiated noise by size, plant and purpose. Every number is a GAMEPLAY_ESTIMATE.

- **Gun damage** is on the missiles' scale by calibre: 127 to 130 mm 2.5 to 3, 114 mm 2.2, 100 mm 1.5, 76 mm 1, 57 mm 0.6 (a Harpoon is 40). Every gun from 57 mm up is dual-purpose: it may be laid on a ship, a contact ashore or an aircraft (amended 23 November 2026; it was ships only, and ashore for 100 mm and over). Its chance a round falls with range to a quarter of the rated figure at the gun's full reach, and halves at 60 kn of target speed, so a jet is all but safe from it and a stopped ship at full reach is hit by fewer than one round in five.
- **Torpedo decoy resistance** (`soft_kill_resistance`) follows the seeker generation: 0.8 to 0.9 for the 1990 pack and the export TEST-71ME, 1.0 to 1.4 for current weapons, 4.0 for wake-homers, which do not listen.
- **Minimum range** of every torpedo is its enable run plus 0.3 nm (the anti-torpedo Paket-NK enables at its minimum range).
- **Wire guidance** (`midcourse_updates`) is set on the tube-launched heavyweights that are steered by wire: Mk 48 (both), Spearfish, F21, Type 18, Yu-6, UGST, TEST-71M and TEST-71ME, Torpedo 62. While the firing unit lives and holds the contact, the round follows that unit's current plot rather than the one it was fired on. The SET-65, the 53-65 wake-homers and the lightweights keep their launch setting.
- **Rocket-thrown torpedoes** (`asw_rocket`, flying at 600 to 620 kn) name their payload: VL-ASROC the Mk 54, Type 07 the Type 97, Yu-8 the Yu-7, the 1990 Rastrub-B the AT-1M and the current one the APR-3. The last two payloads stand for the missile's own lightweight torpedo, which the catalogue does not hold.
- **New hull sonars**: `sonar_2091` (Type 45), `ums_4110` (FREMM), `sonar_2150` (Type 26), `spherion_mrs2000` (Nansen), `aso_94` (Iver Huitfeldt), `zarya_m` (Projects 22350 and 20380), `mgk_355_polinom` (Udaloy), `mg_332_tigan` (Slava); Alvand takes the existing `irn_hull_sonar`. Constellation and Mogami are left with their variable-depth sets alone, as built.
- **Passive sensitivity** is the range at which a set hears a source of noise 1.0. Submarine suites are 36 to 60, towed and variable-depth arrays 26 to 46, hull sets 9 to 15, dipping sets 9 to 18. `tests/test_fix_data_1.gd` pins the resulting range table (a Los Angeles hears a Victor III at 5 kn at 13 nm in a calm sea; a hull sonar at 3).
- **Surface-ship noise** (`acoustic_signature`) is set for every surface platform on the submarines' scale, from 0.03 for a speedboat and 0.14 for a frigate built to hunt submarines to 0.5 for a carrier. Noise rises with the fraction of full speed, so a merchantman at her service speed is still the loudest ship in a convoy.
- **Radar against small craft**: no warship's radar suite is rated under 30 nm against a large ship, the Peykaap's radar signature is 0.25, and the MH-60R's AN/APS-153 is rated 130, so a boat is held by radar beyond a lookout's six miles and the helicopter's radar finds a periscope before an eye does.
- **Removed**: `agm_158b_jassm_er`, `jsm_missile`, `kh38_family` and the sensor `an_aqs_13f`, which nothing carried; `aim9x_family`, a duplicate of `aim9x_air`, which the F-16C now carries.

## The Iceland-Faroe Barrier at sea scale, 23 November 2026

No source was consulted. The layout is a modelling choice made against the game's own sensor and weapon figures, not a reconstruction of any patrol. A Victor III on its 7 kn quiet transit is heard by Dallas at about 10 nm and by Spruance's towed array at about 6, and a Mk 48 reaches 22, so the boat opens 24 nm up its lane from Dallas and 29 from Spruance. Its three lanes run south-west across the ridge's southern flank and cross the barrier line 22 nm apart. The breakout is a circle of 12 nm radius 18 nm beyond the line, not a point the lanes meet. The watch is six hours, because the longest lane takes about five and a half at 7 kn: a boat nobody finds breaks out inside it. A second boat, when one comes, is released between 40 and 80 minutes in, in time to break out too. The water there is 600 to 750 m deep (the game's bathymetry), too shallow for convergence zones. All of these are GAMEPLAY_ESTIMATE values.

## Footprints of installations ashore, 23 November 2026

No source was consulted; every figure is a stated modelling value, not a survey of any site. An installation's `length_m` is the ground it covers end to end, which the 3D view draws its model at. An air station is 2,700 m, which draws its model's runway at 2,400 m, a common main runway at a military jet base. A coastal anti-ship battery is 560 m, a long-range surface-to-air missile site 640 m, a ballistic missile battery 460 m and a drone launch site 380 m: the dispersal of launchers, radars and control posts over a hide, at the length each kind's site model is built to (`tools/art/build_models.py`), so its vehicles are drawn at their own size. The air station's figure is set on `shore_air_station` by hand, since no builder writes it, and on the 1990 airfield by `build_cold_war.py`; the sites' come from `SITE_FOOTPRINT_M` in `theatres_2027.py`.

## Drone radar signature, 23 November 2026

No source was consulted. A radar's detection range goes as the fourth root of its target's radar cross-section, while a platform's `signature_factor` scales a set's rated air range directly. The Mohajer-6's factor is therefore that root of its cross-section over the rated target's: a composite airframe of its size is taken at a hundredth of a fighter's, and 0.01 to the power 0.25 is about 0.3 (it was 0.08, which would stand for a cross-section some 25,000 times smaller than a fighter's). A radiating Arleigh Burke's AN/SPY-1D(V), rated 200 nm against air, holds the drone at about 60 nm. The cross-section ratio and the resulting 0.3 are modelling values derived from that law (`MOHAJER_RADAR_SIGNATURE` in `theatres_2027.py`), not sourced or measured figures.

## Flight School exercise equipment

The Swiftwing, Petrel, Kestrel Bay, Lantern, Signal Dart, Beacon Burst and Prism Guard are original fictional designs. Their silhouettes, capacities and game effects were authored for the Kite Sound flight exercise. The first-hit survival rule and turnaround repairs are game-balance choices.

## Catalogue tooling, 1990 airframes and the first Soviet fighter (30 November 2026)

Checked 30 November 2026 against the pages linked below. Every game number stays a GAMEPLAY_ESTIMATE; the sources establish identity, period and broad physical figures only.

### 1990 aircraft: one row each instead of a shared default

Until this date every 1990 aircraft took one set of builder defaults (health 25, signature 0.6, a 6°/s turn, a 12,000 m ceiling). `tools/scenarios/build_cold_war.py` now has a row per type in `AIRFRAMES`. Ceilings are the published service ceilings to the nearest hundred metres; health, signature, turn, acceleration, climb and decoys are GAMEPLAY_ESTIMATE placed on the 2027 catalogue's scale by type (a Western fighter 30 health and about 0.7 signature, a naval helicopter 20 and 0.25, a four-engined patrol aircraft 35 and 1.1, a Backfire 40 and 1.4).

| Resource | Published service ceiling | Ceiling in the game |
|---|---|---|
| `cw90_f14a` F-14A+ | "53,000 ft (16,000 m) plus" ([Grumman F-14 Tomcat](https://en.wikipedia.org/wiki/Grumman_F-14_Tomcat)) | 16,000 m |
| `cw90_a6e` A-6E | 42,400 ft (12,900 m) ([Grumman A-6 Intruder](https://en.wikipedia.org/wiki/Grumman_A-6_Intruder)) | 12,900 m |
| `cw90_e2c` E-2C | 34,700 ft (10,600 m) ([Grumman E-2 Hawkeye](https://en.wikipedia.org/wiki/Grumman_E-2_Hawkeye)) | 10,600 m |
| `cw90_s3a` S-3A | 40,900 ft (12,500 m) ([Lockheed S-3 Viking](https://en.wikipedia.org/wiki/Lockheed_S-3_Viking)) | 12,500 m |
| `cw90_p3c` P-3C | 28,300 ft (8,600 m) ([Lockheed P-3 Orion](https://en.wikipedia.org/wiki/Lockheed_P-3_Orion)) | 8,600 m |
| `cw90_sh60b` SH-60B | 12,000 ft (3,700 m) ([Sikorsky SH-60 Seahawk](https://en.wikipedia.org/wiki/Sikorsky_SH-60_Seahawk)) | 3,700 m |
| `cw90_sh3h` SH-3H | 14,700 ft (4,480 m) ([Sikorsky SH-3 Sea King](https://en.wikipedia.org/wiki/Sikorsky_SH-3_Sea_King)) | 4,500 m |
| `cw90_ka27` Ka-27PL | 5,000 m ([Kamov Ka-27](https://en.wikipedia.org/wiki/Kamov_Ka-27)) | 5,000 m |
| `cw90_tu22m3` Tu-22M3 | 13,300 m ([Tupolev Tu-22M](https://en.wikipedia.org/wiki/Tupolev_Tu-22M)) | 13,300 m |

### 1990 missiles: one row each

No source was consulted for these; they are modelling values. Each 1990 missile now has a row in the builder's `FLIGHT` table for its radar size in flight, turn rate and, for the area missiles, flight height and intercept ceiling, on the scale the 2027 catalogue already uses (a Harpoon 0.15 and 15°/s; the aircraft-sized P-500 and Kh-22 0.60 and 0.55, as the Vulkan and Kh-32 are; the Phoenix a heavy 40°/s). The area missiles' ceilings (SM-1MR 20 km, SM-2MR 24 km, Shtil 15 km, Fort 25 km) are round GAMEPLAY_ESTIMATE figures above every 1990 target in the game. The point-defence missiles keep an open ceiling on purpose: a high-profile round such as the Kh-22 holds its cruise height to the end in this model, and a real 5 km ceiling would wrongly take Sea Sparrow out of that fight.

### F/A-18F

No source was consulted. `usn_fighter_fa18f` carried airframe figures on a different scale from its single-seat sister (health 20 against 30, signature 0.32 against 0.7, a 14°/s turn against 7, 30 decoys against 8). It now has the F/A-18E's airframe figures; the fit and the slightly shorter endurance are what distinguish it.

### Su-27 and R-73

| Resource | Source | Game values |
|---|---|---|
| `cw90_su27` Su-27 Flanker-B | In Soviet Air Force and Air Defence Forces service from 1985 (formally accepted in August 1990); 21.9 m long, Mach 2.35 (1,350 kn) at height, service ceiling 18,500 m, ten external pylons, N001 Myech radar, SPO-15 warning receiver, R-27 and R-73 missiles; the in-flight refuelling probe belongs to the naval and later variants ([Sukhoi Su-27](https://en.wikipedia.org/wiki/Sukhoi_Su-27)) | Length, top speed and ceiling as published. Health, signature, turn, acceleration, climb, endurance and patrol speeds are GAMEPLAY_ESTIMATE beside the F-14A+. Land-based (`launch_requirement` runway), no refuelling. Four R-73 only: the six R-27 stations are empty until that missile is in the catalogue, and the infrared search-and-track set is not modelled |
| `cw90_r73` R-73 / AA-11 Archer | In service 1984; all-aspect infrared homing, 40° off-boresight, Mach 2.5, about 30 km at height, 7.4 kg warhead, 105 kg; carried by the Su-27 and MiG-29 ([R-73 (missile)](https://en.wikipedia.org/wiki/R-73_(missile))) | 10 nm, 1,650 kn, damage 32 and hit chance 0.66 are GAMEPLAY_ESTIMATE set beside the period AIM-9M (8 nm, 1,600 kn, 34, 0.65): a little more reach and agility, a smaller warhead |
| `cw90_n001` N001 Myech | Designation as above; the page gives no detection range | Search ranges are GAMEPLAY_ESTIMATE, well under the AWG-9's (70 nm against air beside 130) |
| `cw90_spo15` SPO-15 Beryoza | Designation as above | The same game values as the period Western aircraft warning suite; GAMEPLAY_ESTIMATE |

### Hand-kept tables completed

No source was consulted. Eight platform categories that scored at their domain's default now have their own balance-sheet values (transport dock 500, hospital ship 400, expedition ferry 300, aviation support tender 200, transport and search aircraft 60, seaplane and deck trainer 40): modelling values in the order of magnitude of their neighbours. Sweden and the multinational NH90 were missing from the recognition brief's coalition and are now briefed as friendly to BLUE. The generated 1990 Soviet fleet is led by a Slava-class cruiser rather than a second Nimitz; the generated 2027 Russian fleet still borrows the Shandong, and `ScenarioWorkshop.FLEETS` says so in its `borrowed` field.

## 1990 order of battle: Soviet capital ships, aircraft and missiles (30 November 2026)

Checked 30 November 2026 against the pages linked below, except where a row says "from memory": those figures were not re-read on that date and should be treated as unverified. Every game number stays a GAMEPLAY_ESTIMATE; the sources establish identity, period, dimensions, speed and fit only. All ids carry the `cw90_` prefix and are written by `tools/scenarios/build_cold_war.py`.

### Ships and submarines

| Resource | Source | Game values |
|---|---|---|
| `cw90_kirov` Kirov-class battlecruiser | From memory of [Kirov-class battlecruiser](https://en.wikipedia.org/wiki/Kirov-class_battlecruiser): 252 m, 28.5 m beam, about 24,300 t standard and 28,000 t full load, 32 kn; 20 P-700 Granit, 96 S-300F in twelve rotary launchers, two Osa-M launchers, three helicopters; the lead ship alone carries the twin Metel (SS-N-14) launcher and two single 100 mm guns, the later ships a twin 130 mm mount | Lead-ship fit. Full-load displacement, as the catalogue's other hulls use. Health 230 and radar size 1.6 sit between Slava (145, 1.0) and Nimitz (400, 3.0) by displacement; six fire-control channels for her two directors against Slava's four for one. The Metel launcher is represented by the catalogue's Rastrub-B with fourteen rounds |
| `cw90_kiev` Kiev-class aviation cruiser | 273 m, 42,000 to 45,000 t full load, 32 kn; eight P-500 Bazalt launchers on the foredeck with eight reloads below on Kiev and Minsk, two M-11 Shtorm and two Osa-M launchers, two twin AK-726 76 mm mounts, eight AK-630, ten torpedo tubes; 12 Yak-38 and 16 Ka-25 or Ka-27; MR-600 Voskhod and MR-710 Fregat radars, MG-342 Orion sonar ([Kiev-class aircraft carrier](https://en.wikipedia.org/wiki/Kiev-class_aircraft_carrier)) | Eight Bazalt only: the reloads are not counted. Category `VTOL carrier` (800 points) so that the chart, the defence priority and the AI's target words treat her as a carrier; `aviation_facility` stovl; capacity 30, default group six Yak-38M and four Ka-27. The nuclear anti-submarine rocket launcher is omitted |
| `cw90_krivak` Krivak II-class frigate | 123.5 m, 14.1 m beam, 3,300 t standard and 3,575 t full, 32 kn; one four-tube SS-N-14 launcher, two Osa-M launchers with 40 missiles, two twin 76 mm mounts in the Krivak I and two single 100 mm guns in the Krivak II (Project 1135M), two RBU-6000, eight 533 mm tubes ([Krivak-class frigate](https://en.wikipedia.org/wiki/Krivak-class_frigate)) | Krivak II. The page lists the radar and sonar of the modernised ships; the Head Net C radar and the Titan-2 hull and Vega variable-depth sonars given here are the original fit, from memory. The RBU-6000 launchers are not modelled (no unguided depth-charge rocket exists in the game) |
| `cw90_oscar2` Oscar II-class submarine | Project 949A: 155 m, 18.2 m beam, 14,700 t surfaced and 19,400 t submerged, 32 kn submerged, test depth 600 m; 24 P-700 Granit, four 533 mm and two 650 mm tubes, 28 torpedo-room weapons ([Oscar-class submarine](https://en.wikipedia.org/wiki/Oscar-class_submarine)). First boats commissioned from 1986: from memory | Submerged displacement, as the other boats use. Maximum depth 420 m on the scale that gives a Los Angeles 300; radiated noise 0.22 beside the Victor III's 0.20; health 95 for a very large double hull. Eight 65-76, twelve TEST-71M, eight 53-65K. The anti-submarine missiles of the torpedo room are omitted (nuclear, or no submerged rocket launch in the model). MGK-540 Skat-3 sonar: designation from memory |
| `cw90_kilo` Kilo-class submarine (Project 877) | From memory of [Kilo-class submarine](https://en.wikipedia.org/wiki/Kilo-class_submarine): 72.6 m, 3,076 t submerged, 17 kn submerged, six 533 mm tubes and 18 torpedoes, MGK-400 Rubikon sonar, in Soviet service from 1980 | Battery figures and depths copy the catalogue's 2027 Project 877 (`rfn_ssk_kilo_877`); noise 0.06 beside its 0.05. No missiles |
| `cw90_knox` Knox-class frigate | 134 m, 14.25 m beam, 4,130 t full load, 27 kn; one 5-inch/54 Mk 42, an eight-cell ASROC launcher with sixteen rounds and two cells converted for Harpoon, Mk 32 tubes, Phalanx in place of the earlier Sea Sparrow, one SH-2 Seasprite; AN/SPS-40, AN/SQS-26, AN/SQR-18 ([Knox-class frigate](https://en.wikipedia.org/wiki/Knox-class_frigate)) | Twelve ASROC and four Harpoon share the box launcher (`launcher_groups`); one fire-control channel and no area missile |
| `cw90_chilikin` Boris Chilikin-class oiler | Project 1559V, six built in the 1970s: 162.3 m, 21.4 m beam, 22,460 t full load, 16 kn; 57 mm and 30 mm guns as built ([Boris Chilikin-class fleet oiler](https://en.wikipedia.org/wiki/Boris_Chilikin-class_fleet_oiler)) | Unarmed here (the guns were landed from most units: from memory). Health, radar size and noise copy the scale of the 2027 Type 903A |

### Aircraft

| Resource | Source | Game values |
|---|---|---|
| `cw90_yak38` Yak-38M | 16.37 m, 7.32 m span, 1,050 km/h (570 kn), ceiling 11,000 m, four pylons for two R-60 or R-60M, two Kh-23, gun pods or bombs; no radar is listed ([Yakovlev Yak-38](https://en.wikipedia.org/wiki/Yakovlev_Yak-38)) | No radar; one hour's endurance for a published 1,300 km range and vertical landing reserves; health 26 and signature 0.55 for a small jet |
| `cw90_a50` A-50 | In service 1985; 46.6 m, 50.6 m span, 850 km/h (460 kn), cruise 750 to 800 km/h, four hours on station at 1,000 km; radar ranges are quoted up to 650 km against aircraft and 300 to 400 km against ships ([Beriev A-50](https://en.wikipedia.org/wiki/Beriev_A-50)) | The radar is set a little under the period Hawkeye's against aircraft (220 nm beside 250) and over it at sea (150 beside 130): GAMEPLAY_ESTIMATE, not the page's figures. Ceiling 12,000 m, the transport's, rather than the 15,500 m the page prints; seven hours' endurance |
| `cw90_tu95rts` Tu-95RTs | A maritime reconnaissance and missile-targeting variant with a large sea-search radar under the centre fuselage, 40 built, retired 1993 to 1994; the family: 46.2 m, 925 km/h (499 kn), cruise 710 km/h (380 kn) ([Tupolev Tu-95](https://en.wikipedia.org/wiki/Tupolev_Tu-95)) | Airframe figures follow the catalogue's Tu-142. The radar's name (Uspekh / Big Bulge) is from memory; its 190 nm sea search is a GAMEPLAY_ESTIMATE above the Backfire's 160. Unarmed; fourteen hours' endurance |
| `cw90_tu16k` Tu-16K-26 | 34.8 m, 33 m span, 1,050 km/h (570 kn), range 7,200 km, ceiling 12,800 m; the K-26 variant carries two KSR-5 under the wings ([Tupolev Tu-16](https://en.wikipedia.org/wiki/Tupolev_Tu-16)) | Radar name (Rubin-1) from memory, reach GAMEPLAY_ESTIMATE under the Backfire's |
| `cw90_mig29`, `cw90_mig31`, `cw90_su24m` | From memory of [MiG-29](https://en.wikipedia.org/wiki/Mikoyan_MiG-29) (17.3 m, Mach 2.25, 18,000 m), [MiG-31](https://en.wikipedia.org/wiki/Mikoyan_MiG-31) (22.7 m, Mach 2.83, 20,600 m, Zaslon radar, four R-33) and [Su-24](https://en.wikipedia.org/wiki/Sukhoi_Su-24) (22.5 m, 1,654 km/h at height, 11,000 m; naval regiments from 1989-90) | Radar reaches are GAMEPLAY_ESTIMATE on the AWG-9's scale (N019 45 nm, Zaslon 110). The MiG-31 reuses the model of the 2027 MiG-31K |
| `cw90_fa18c`, `cw90_ea6b` | From memory of [F/A-18 Hornet](https://en.wikipedia.org/wiki/McDonnell_Douglas_F/A-18_Hornet) (17.1 m, Mach 1.8, 50,000 ft) and [EA-6B Prowler](https://en.wikipedia.org/wiki/Northrop_Grumman_EA-6B_Prowler) (18.2 m, 566 kn, 37,600 ft, four crew, AN/ALQ-99 pods, HARM) | The Prowler's jammer is set under the 2027 Growler's (60 nm and strength 1.3 beside 70 and 1.6) |
| `cw90_sh2f` SH-2F | 143 kn at sea level, ceiling 22,500 ft (6,900 m), rotor 13.41 m, fuselage 11.68 m, two Mk 46, LN-66HP radar ([Kaman SH-2 Seasprite](https://en.wikipedia.org/wiki/Kaman_SH-2_Seasprite)) | Length 16.0 m over the turning rotor: from memory. Buoy count and endurance are game estimates |
| `cw90_su27` Su-27 | As recorded above | Now two R-27ER, two R-27R and four R-73 on eight of its ten stations |
| `cw90_nimitz` default air group | No source consulted | A custom fleet's 1990 Nimitz now defaults to sixteen aircraft (four F-14A+, four F/A-18C, two A-6E, one EA-6B, one E-2C, two S-3A, two SH-3H); Carrier Watch's own 28 are unchanged |

### Weapons

Reach is compressed as the catalogue already does it for each family, and the note says against which existing round.

| Resource | Source | Game values |
|---|---|---|
| `cw90_granit` P-700 Granit | SS-N-19, in service 1983: 7,000 kg, 750 kg warhead, 300 nmi (556 km), Mach 1.6 low and Mach 2.5 high; carried by the Oscar and Kirov classes ([P-700 Granit](https://en.wikipedia.org/wiki/P-700_Granit)) | 250 nm, 1,450 kn, damage 85: set just beyond the period P-500 (220 nm, 1,350 kn, 80), whose own published reach is of the same order. Flight height 5,000 m follows the P-500's convention |
| `cw90_ksr5` KSR-5 | AS-6 Kingfish, in service 1969: 4,500 kg, 930 to 1,000 kg warhead, up to 400 km, Mach 2 to 3; two under a Tu-16 ([KSR-5](https://en.wikipedia.org/wiki/Raduga_KSR-5)) | 120 nm, 1,750 kn, damage 85: the Kh-22's compression (180 nm for a published 600 km) applied to 400 km |
| `cw90_kh58` Kh-58 | AS-11 Kilter, in service 1982: 650 kg, 149 kg warhead, up to 120 km, Mach 3.6, passive radar seeker, carried by the Su-24M; the 250 km Kh-58U dates from 1991 ([Kh-58](https://en.wikipedia.org/wiki/Kh-58)) | 55 nm, 1,500 kn, damage 20 beside the 2027 Kh-31P (60 nm, 1,400 kn, 16) |
| `cw90_agm88` AGM-88B HARM | From memory of [AGM-88 HARM](https://en.wikipedia.org/wiki/AGM-88_HARM): 66 kg warhead, Mach 2 class, about 150 km | 70 nm beside the 2027 HARM's 80; otherwise its values |
| `cw90_kh23` Kh-23M | AS-7 Kerry, listed among the Yak-38's weapons (page above). Radio-command guidance, about 10 km and a 111 kg warhead: from memory | 5 nm, damage 20 beside the Maverick's 22; no seeker for chaff to work on |
| `cw90_aim7m` AIM-7M | In service 1982: 40 kg warhead, 70 km (38 nmi), Mach 4, semi-active radar homing ([AIM-7 Sparrow](https://en.wikipedia.org/wiki/AIM-7_Sparrow)) | 26 nm, 2,000 kn, damage 42: about two thirds of the published reach, as the Phoenix is (65 nm for 100). Needs the launching fighter's radar to the end (`semi_active_radar_homing`) |
| `cw90_r27`, `cw90_r27er` R-27R and R-27ER | AA-10 Alamo-A and -C, in service 1983: 39 kg warhead, 73 km and 117 km, semi-active radar homing; the R-27T and ET are infrared ([R-27](https://en.wikipedia.org/wiki/R-27_(air-to-air_missile))) | 25 nm and 40 nm, damage 41, the same compression. The infrared variants are not in the catalogue |
| `cw90_r33` R-33 | AA-9 Amos, in service 1981: 47.5 kg warhead, 120 km, inertial and semi-active radar homing, MiG-31 only ([R-33](https://en.wikipedia.org/wiki/R-33_(missile))) | 42 nm, damage 46 beside the Phoenix's 65 nm and 50 |
| `cw90_r60` R-60M | AA-8 Aphid, listed among the Yak-38's weapons. About 8 km and a 3.5 kg warhead: from memory | 4 nm, damage 22: half the period Sidewinder's reach |
| `cw90_shtorm` M-11 Shtorm | SA-N-3 Goblet, in service 1969: radio command, 30 km for the first missile and 55 km for the later one, altitudes 100 to 25,000 m, Mach 3, 80 kg warhead; two twin launchers in the Kiev class ([M-11 Shtorm](https://en.wikipedia.org/wiki/M-11_Shtorm)) | 26 nm, damage 40, hit chance 0.44; `intercept_min_altitude_m` 100, so a sea-skimmer is left to Kiev's Osa-M and AK-630, as the S-300F's 25 m floor leaves it to Slava's |
| `cw90_65_76` 65-76 Kit | In service 1976: 650 mm, 450 kg warhead, 50 km at 50 kn or 100 km at 30 kn; the page gives sonar and wire guidance for the family and wake homing for a later variant ([Type 65 torpedo](https://en.wikipedia.org/wiki/Type_65_torpedo)) | 27 nm at 50 kn, damage 115, modelled as a wake-homer like the period 53-65K (wake homing for the 65-76 itself is from memory) |
| `cw90_asroc` RUR-5 ASROC | From memory of [RUR-5 ASROC](https://en.wikipedia.org/wiki/RUR-5_ASROC): a rocket-thrown Mk 46, about 10 km | 6 nm at 600 kn; the payload is `cw90_mk46` |
| `cw90_mk42`, `cw90_ak726` | Named on the Knox and Kiev pages above | The values of the period 5-inch and 76 mm guns, with a slightly lower hit chance for the older mounts |

### Sensors

No source was consulted for any sensor's performance. The designations come from the pages above or from memory (Top Pair, Top Sail, Head Net C, Big Bulge, Shmel, Rubin-1, N019, Zaslon, Orion-A, MG-332 Titan-2, MG-325 Vega, MGK-540 Skat-3, AN/APG-65, AN/ALR-67, AN/ALR-66, AN/ALQ-99, AN/SQR-18A, Don-2). Reaches are GAMEPLAY_ESTIMATE on the 1990 catalogue's scale: air search 80 to 170 nm between the frigates' set and the capital ships' beside the SPS-49's 145; hull sonars 9 to 13 beside the SQS-53B's 13; the Vega variable-depth body at the bottom of the towed family (26); the Oscar's suite 42 between the Victor's 36 and the Los Angeles's 50.

### Scoring, generated fleets and what is left out

Three new categories have balance-sheet values in `MissionManager.CATEGORY_POINTS`: `VTOL carrier` 800, `battlecruiser` 650, `nuclear cruise missile submarine` 600. A generated 1990 Soviet fleet is now led by the Kiev-class ship and draws the Krivak among its escorts; the American one draws the Knox. Kirov, the Oscar II, the Kilo and the oiler are in no generated fleet and no shipped operation yet.

Left out because the model has no mechanic for them: the RBU-6000 and other unguided anti-submarine rocket launchers, the nuclear anti-submarine weapons (SUW-N-1, SS-N-15), submerged launch of the SS-N-16, the infrared R-27T and R-40, bombs and rocket pods for the Yak-38 and Su-24M, replenishment at sea. Not added: the anti-radar KSR-5P and Kh-22P, a 1990 amphibious ship, the Ka-25 targeting helicopter, the F-14's Sparrow fit (a test holds the Tomcat to Phoenix and Sidewinder).
