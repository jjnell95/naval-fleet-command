extends SceneTree
## The simulation's cost per tick and the battle it produces, in one headless run: the oracle for a
## change meant to make the game faster without changing what happens in it.
##
##   godot --headless --path . --script tools/sim_bench.gd -- --scenario=res://data/scenarios/pacific_02_taiwan_strait.json --seed=31 --span=1200
##
## Both sides are flown by the AI from the start of the scenario (or from a save made at --from,
## kept under work/bench/ and reused, so a long opening is played once). Every --every simulated
## seconds it prints a digest of the full simulation state (SimSnapshot.capture); an optimisation
## must leave every digest unchanged. It then prints the tick's wall time (mean, median, p95, p99, max)
## and the mean of each profiler path per tick, sim/* and sensors/*.
##
## Flags, after a bare `--`:
##   --scenario=res://...   default the Taiwan Strait
##   --fleet=N              instead, the fleet-scale recipe the tests use with N hulls (1000)
##   --seed=N               default 31
##   --from=S               start from a save at S simulated seconds (default 0: from the start)
##   --span=S               simulated seconds stepped (default 600)
##   --every=S              digest interval in simulated seconds (default 60)
##   --trace-steps         print each step and its profiler paths in microseconds as JSON
##   --path-max            also show the maximum time spent on each path
##   --fresh                rebuild the save at --from
##   --no-digest            skip the digests (timing only; capture costs a little)

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var script: GDScript = load("res://tools/sim_bench_run.gd")
	if script == null or not script.can_instantiate():
		quit(1)
		return
	quit(await script.new().run(self))
