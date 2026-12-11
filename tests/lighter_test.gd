extends SceneTree
const Sim = preload("res://scripts/lighter_state.gd")
var checks := 0
var failures := 0

func fresh():
	var sim := Sim.new()
	sim.calm_failure_chance = 0.0
	sim.acquire()
	return sim

func ignite(sim) -> void:
	sim.set_holding(false)
	sim.set_holding(true)
	sim.advance(sim.required_hold() + 0.001, 0.0)
	sim.set_holding(false)

func _initialize() -> void:
	var sim := Sim.new()
	sim.set_holding(true)
	sim.advance(5.0, 0)
	check(sim.state == Sim.State.MISSING, "Cannot ignite before pickup")
	sim = fresh()
	check(not sim.has_extinguished, "Timer remains undiscovered initially")
	sim.set_holding(true)
	sim.advance(0.3, 0)
	sim.set_holding(false)
	check(sim.state == Sim.State.READY and not sim.is_lit(), "A tap cannot ignite")
	ignite(sim)
	check(sim.is_lit(), "Holding long enough can ignite")
	check(not sim.has_extinguished, "First flame does not reveal timer")
	sim.advance(39.99, 1.25)
	check(sim.is_lit(), "Slow movement preserves flame before forty seconds")
	sim.advance(0.01, 0)
	check(sim.state == Sim.State.COOLING and sim.has_extinguished, "Overheating reveals timer and extinguishes")
	sim.set_holding(true)
	sim.advance(4.99, 0)
	check(sim.state == Sim.State.COOLING, "Holding cannot bypass cooling")
	sim.advance(0.01, 0)
	check(sim.state == Sim.State.READY and is_zero_approx(sim.heat_seconds), "Cooldown lasts five seconds")
	sim.advance(3.0, 0)
	check(not sim.is_lit(), "Held button cannot auto-reignite after cooldown")
	ignite(sim)
	sim.advance(0.08, 3)
	check(sim.is_lit(), "Brief speed spike is tolerated")
	sim.advance(0.08, 3)
	check(sim.is_lit(), "Sustained fast movement no longer extinguishes")
	ignite(sim)
	sim.set_holding(true)
	check(not sim.is_lit(), "Pressing while lit extinguishes")
	sim.advance(10, 0)
	check(not sim.is_lit(), "Keeping held after extinguishing never retries")
	sim.set_holding(false)
	sim.calm_failure_chance = 1.0
	sim.set_holding(true)
	sim.advance(1.0, 0)
	check(sim.state == Sim.State.READY and sim.awaiting_release, "Failed ignition requires release")
	var attempts: int = sim.total_strikes
	sim.advance(20, 0)
	sim.set_holding(true)
	sim.advance(20, 0)
	check(sim.total_strikes == attempts, "Long hold cannot retry a failed ignition")
	sim.set_holding(false)
	sim.calm_failure_chance = 0.0
	sim.set_holding(true)
	sim.advance(1, 0)
	check(sim.is_lit(), "Release and fresh hold permit a new attempt")
	sim = fresh()
	sim.set_holding(true)
	sim.advance(1, 0)
	sim.extinguish("wind")
	sim.advance(10, 0)
	check(not sim.is_lit(), "Wind extinction also requires a new hold")
	sim = fresh()
	ignite(sim)
	sim.advance(30, 0)
	sim.extinguish("manual")
	ignite(sim)
	check(sim.heat_seconds > 20.0, "Re-ignition retains heat after the off-time cooling")
	sim.advance(40.01 - sim.heat_seconds, 0)
	check(sim.state == Sim.State.COOLING, "Retained heat still reaches the forty-second cap")
	var ghost = fresh()
	check(ghost.haunted_failure_chance > ghost.calm_failure_chance, "Haunting raises failure probability")
	ghost.set_haunted(true)
	check(ghost.required_hold() > Sim.HOLD_SECONDS, "Haunting takes a longer deliberate hold")
	ghost.haunted_failure_chance = 1.0
	ghost.set_holding(true)
	ghost.advance(1.5, 0)
	check(not ghost.is_lit() and ghost.awaiting_release, "Ghost ignition can fail without automatic retry")
	ghost.set_holding(false)
	ghost.haunted_failure_chance = 0.0
	ghost.set_holding(true)
	ghost.advance(1.5, 0)
	check(ghost.is_lit(), "Ghost ignition can succeed")
	# Repeatable seed verifies both random outcomes occur, not a fixed retry order.
	var random_sim = fresh()
	random_sim.rng.seed = 417
	random_sim.calm_failure_chance = 0.5
	var successes := 0
	var failed_attempts := 0
	for i in 40:
		random_sim.set_holding(false)
		random_sim.set_holding(true)
		random_sim.advance(1.0, 0)
		if random_sim.is_lit():
			successes += 1
			random_sim.extinguish("manual")
		else:
			failed_attempts += 1
	check(successes > 0 and failed_attempts > 0, "Ignition uses a random roll rather than fixed failures")
	for step in [1.0 / 30, 1.0 / 60, 1.0 / 144, 0.37]:
		var timed = fresh()
		ignite(timed)
		var elapsed := 0.0
		while elapsed < 39.5:
			var dt := minf(step, 39.5 - elapsed)
			timed.advance(dt, 1.25)
			elapsed += dt
		check(timed.is_lit(), "Frame-independent burn " + str(step))
		timed.advance(0.51, 0)
		check(timed.state == Sim.State.COOLING, "Frame-independent overheat " + str(step))
	print("PASS: " if failures == 0 else "FAILED: ", checks, " lighter checks")
	quit(0 if failures == 0 else 1)

func check(condition: bool, description: String) -> void:
	if not condition:
		push_error("FAIL: " + description)
		failures += 1
	checks += 1
