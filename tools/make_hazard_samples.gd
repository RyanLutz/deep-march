extends SceneTree

## Makes the hazard sounds (system-sites_hazard.md): Geiger click, mine click, gas wind loop.
## Run (then import once): Godot --headless --path . --script res://tools/make_hazard_samples.gd
## Godot --headless --path . --import

const RATE := 22050
const DIR := "res://assets/audio/hazard/"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	_save("geiger_click", _click(0.02, 900.0, 0.9, 7))
	_save("mine_click", _mine_click())
	_save("gas_wind_loop", _wind(4.0))
	quit()


## Short noise burst with a fast decay.
func _click(sec: float, tone_hz: float, level: float, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var n := int(sec * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / float(n)
		var env := exp(-9.0 * t) * minf(float(i) / 8.0, 1.0)
		out[i] = (rng.randf_range(-1.0, 1.0) * 0.7 + sin(TAU * tone_hz * float(i) / RATE) * 0.3) * env * level
	return out


## Two clicks 25 ms apart, lower: a small latch.
func _mine_click() -> PackedFloat32Array:
	var a := _click(0.012, 450.0, 0.8, 11)
	var b := _click(0.02, 280.0, 0.6, 12)
	var gap := PackedFloat32Array()
	gap.resize(int(0.013 * RATE))
	a.append_array(gap)
	a.append_array(b)
	return a


## Low-passed noise with a slow swell. The end is cross-faded into the start so it loops without a click.
func _wind(sec: float) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var n := int(sec * RATE)
	var fade := int(0.5 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var lp := 0.0
	var lp2 := 0.0
	for i in n + fade:
		lp += (rng.randf_range(-1.0, 1.0) - lp) * 0.06
		lp2 += (lp - lp2) * 0.25
		raw[i] = lp2 * 3.0
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var v := raw[i]
		if i < fade:
			var k := float(i) / float(fade)
			v = raw[i] * k + raw[n + i] * (1.0 - k)
		var swell := 0.75 + 0.25 * sin(TAU * 2.0 * float(i) / float(n))
		out[i] = clampf(v * swell, -1.0, 1.0) * 0.8
	return out


func _save(file: String, samples: PackedFloat32Array) -> void:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	var err := s.save_to_wav(DIR + file + ".wav")
	print("[make_hazard_samples] %s: %d samples, err %d" % [file, samples.size(), err])
