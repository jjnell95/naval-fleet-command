# Game systems before the new work

Read-only audit of [4e63090](https://github.com/jjnell95/naval-fleet-command/tree/4e63090). The line numbers refer to that commit. These are game rules. All measurements and timings are estimates for play.

| Player question | State | Evidence at the baseline | Work to do |
|---|---|---|---|
| Can aircraft act without a fresh order? | Partial | `scripts/simulation/air_mission_manager.gd:777–820,1340–1387` handles alert launches and combat patrols. `scripts/simulation/unit_manager.gd:526–550` covers investigation. The switches at `scripts/core/game_options.gd:37–43` cover other cases. | Offer an opt-in rule for independent aircraft. Preserve player tasks and existing mission behavior. |
| Can I change the next sortie on deck? | Partial | `scripts/simulation/scenario_loader.gd:247–255,349–363` supplies the original fit and stock. `scripts/simulation/aviation_manager.gd:573–605` spends time and stock restoring it. `scripts/ui/air_operations.gd:957–994` plans a mission. | Let the player change the role of ready aircraft and see the cost in time and stock before committing. |
| Can the game identify a contact? | Present | `scripts/simulation/track_manager.gd:629–690,721–766` separates class evidence, briefed allegiance, identification by sight, manual designation and an observed hostile act. | Keep the distinction between a likely class and hostile intent. Supply briefs for generated battles. |
| Do conditions affect the watch? | Partial | `scripts/systems/detection.gd:24–102` and `scripts/simulation/simulation.gd:324–336` apply weather and light to the contact picture. `scripts/simulation/aviation_manager.gd:87–105,418–431,573–578` has no corresponding deck cycle adjustment. | Make demanding conditions visible in deck times. Use the same rule for both sides. |
| Can a damaged deck stop operations? | Partial | `scripts/simulation/aviation_manager.gd:87–105,418–431,516–543` checks fire and general damage at different stages. There is no distinct flight deck condition. | Treat a closed deck consistently during launch, approach, diversion and repair. |
| Does slowing down start the array? | Absent | `scripts/systems/towed_array.gd:48–75,94–110` waits for an order and automates recovery. The computer can initiate a search at `scripts/systems/ai_controller.gd:1074–1090`. | Add a switch for automatic handling with a manual override. |

## Campaign scope

`scripts/core/campaign_book.gd:3–6,35–69` uses the best result in the log to open each operation. The forces in `data/campaigns.json` move between theatres. Among the starting rosters, the same ship returns twice across the seven operations, once per campaign. Spruance returns in Carrier Watch and Jack H. Lucas returns in Taiwan Strait. A ship of the same class with another name is a different ship.

Carryover is optional. Keep independent games and the existing score gates available. Use the campaign and ship identity to associate a loss or serious damage with a later appearance. Count aircraft losses more heavily in the Force term while leaving its 20-point ceiling intact.

The editor keeps contested stations. Harbor Relief leaves Fleet Builder with no replacement. The game remains single-player.
