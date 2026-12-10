class_name LighterState
extends RefCounted

signal changed
signal extinguished(reason: String)
signal strike(failed: bool)
signal ignited

const MAX_BURN_SECONDS := 40.0
const COOLDOWN_SECONDS := 5.0
const WIND_SPEED := 1.75
const WIND_GRACE_SECONDS := 0.16
const HOLD_SECONDS := 0.85
const HAUNTED_HOLD_SECONDS := 1.35
enum State { MISSING, READY, LIT, COOLING, IGNITING }
var state: State = State.MISSING
var heat_seconds := 0.0
var cooldown_remaining := 0.0
var fast_movement_seconds := 0.0
var ignition_elapsed := 0.0
var holding := false
var has_extinguished := false
var haunted := false
var calm_failure_chance := 0.12
var haunted_failure_chance := 0.68
var rng := RandomNumberGenerator.new()
var awaiting_release := false
var total_strikes := 0

func _init() -> void:
	rng.randomize()

func acquire() -> void:
	if state == State.MISSING:
		state = State.READY
		changed.emit()

func set_holding(pressed: bool) -> void:
	if not pressed:
		holding = false
		awaiting_release = false
		cancel_ignition()
		return
	if holding:
		return
	holding = true
	if awaiting_release:
		return
	if state == State.LIT:
		extinguish("manual")
	elif state == State.READY:
		state = State.IGNITING
		ignition_elapsed = 0.0
		changed.emit()

func cancel_ignition() -> void:
	if state == State.IGNITING:
		state = State.READY
		ignition_elapsed = 0.0
		changed.emit()

func set_haunted(active: bool) -> void:
	haunted = active

func required_hold() -> float:
	return HAUNTED_HOLD_SECONDS if haunted else HOLD_SECONDS

func ignition_progress() -> float:
	return clampf(ignition_elapsed / required_hold(), 0.0, 1.0) if state == State.IGNITING else 0.0

func advance(delta: float, actual_horizontal_speed: float) -> void:
	if delta <= 0.0:
		return
	match state:
		State.IGNITING:
			heat_seconds = maxf(0.0, heat_seconds - delta * MAX_BURN_SECONDS / COOLDOWN_SECONDS)
			if not holding:
				cancel_ignition()
				return
			ignition_elapsed += delta
			if ignition_elapsed >= required_hold():
				total_strikes += 1
				var chance := haunted_failure_chance if haunted else calm_failure_chance
				var failed := rng.randf() < chance
				strike.emit(failed)
				ignition_elapsed = 0.0
				if failed:
					state = State.READY
					awaiting_release = true
				else:
					state = State.LIT
					fast_movement_seconds = 0.0
					ignited.emit()
				changed.emit()
		State.LIT:
			heat_seconds = minf(heat_seconds + delta, MAX_BURN_SECONDS)
			if heat_seconds >= MAX_BURN_SECONDS:
				state = State.COOLING
				cooldown_remaining = COOLDOWN_SECONDS
				fast_movement_seconds = 0.0
				has_extinguished = true
				awaiting_release = holding
				extinguished.emit("heat")
				changed.emit()
				return
			fast_movement_seconds = fast_movement_seconds + delta if actual_horizontal_speed > WIND_SPEED else 0.0
			if fast_movement_seconds >= WIND_GRACE_SECONDS:
				extinguish("wind")
		State.COOLING:
			cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
			heat_seconds = MAX_BURN_SECONDS * cooldown_remaining / COOLDOWN_SECONDS
			if cooldown_remaining <= 0.00001:
				cooldown_remaining = 0.0
				heat_seconds = 0.0
				state = State.READY
				changed.emit()
		State.READY:
			heat_seconds = maxf(0.0, heat_seconds - delta * MAX_BURN_SECONDS / COOLDOWN_SECONDS)

func is_lit() -> bool:
	return state == State.LIT

func extinguish(reason: String) -> void:
	if state != State.LIT:
		return
	state = State.READY
	has_extinguished = true
	awaiting_release = holding
	fast_movement_seconds = 0.0
	extinguished.emit(reason)
	changed.emit()
