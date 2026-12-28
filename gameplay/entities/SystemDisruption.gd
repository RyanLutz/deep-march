extends RefCounted
class_name SystemDisruption

## Disruption of the ship systems (system-tethers_and_disruption.md §3). One per Ship, server only.
## Ship and its parts ask is_on(system). Never damages hull and never writes motion. Not saved.

const SYSTEMS: Array[StringName] = [&"engines", &"steering", &"weapons", &"shields", &"sensors", &"power"]
const NORMAL := &"normal"
const SPORADIC := &"sporadic"
const DISABLED := &"disabled"
## Off until a repair: every part that carries the system is broken (phase-damage_resolution.md §Part damage).
const BROKEN := &"broken"

var cfg: DisruptionConfig
var _level := {}      # system -> 0..1; only disrupted systems have an entry
var _disabled := {}   # system -> true from level 1 until below restart_below
var _off := {}        # system -> the current sporadic pulse is off
var _pulse := {}      # system -> seconds left of the current pulse
var _state := {}      # system -> last state that tick() reported
var _broken := {}     # system -> true while broken (part damage); no recovery, no pulses


func _init(config: DisruptionConfig) -> void:
	cfg = config


func add(system: StringName, amount: float) -> void:
	if not system in SYSTEMS or amount <= 0.0:
		return
	_level[system] = minf(level(system) + amount, 1.0)
	if _level[system] >= 1.0:
		_disabled[system] = true


func level(system: StringName) -> float:
	return _level.get(system, 0.0)


## Part damage: a broken system is off until set_broken(system, false) (a repair rebuilds the ship).
func set_broken(system: StringName, on: bool) -> void:
	if on:
		_broken[system] = true
	else:
		_broken.erase(system)


func state(system: StringName) -> StringName:
	if _broken.has(system):
		return BROKEN
	if _disabled.has(system):
		return DISABLED
	return SPORADIC if level(system) >= cfg.sporadic_from else NORMAL


func is_on(system: StringName) -> bool:
	return not _broken.has(system) and not _disabled.has(system) and not _off.get(system, false)


func is_disrupted() -> bool:
	return not _level.is_empty()


## Recovery and sporadic pulses. Returns the systems whose state changed.
func tick(delta: float, recover_per_sec: float) -> Array[StringName]:
	var changed: Array[StringName] = []
	for system: StringName in _level.keys():
		_level[system] = maxf(0.0, _level[system] - recover_per_sec * delta)
		if _disabled.has(system) and _level[system] < cfg.restart_below:
			_disabled.erase(system)
		var now := state(system)
		if now == SPORADIC:
			_pulse[system] = float(_pulse.get(system, 0.0)) - delta
			if _pulse[system] <= 0.0:
				_pulse[system] = randf_range(cfg.pulse_min_sec, cfg.pulse_max_sec)
				_off[system] = randf() < _level[system]   # more disruption, larger off share
		else:
			_pulse.erase(system)
			_off.erase(system)
		if now != _state.get(system, NORMAL):
			_state[system] = now
			changed.append(system)
		if _level[system] <= 0.0:
			_level.erase(system)
			_state.erase(system)
	return changed
