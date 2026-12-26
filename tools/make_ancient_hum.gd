extends SceneTree

## Makes the two hum loops of the ancient gates (system-sites_ancient_gate.md §6.5).
## Godot --headless --path . --script res://tools/make_ancient_hum.gd
## Binaural: each partial is `beat` Hz apart between the left and the right ear. All frequencies are multiples of
## 1 / SEC, so the loop has no seam.

const RATE := 22050
const SEC := 8


func _init() -> void:
	# working gate: a pure chord, 4 Hz beat. Collapsed gate: the same root, false partials, 7 Hz beat, drop-outs.
	_make("gate_hum_loop", [55.0, 82.5, 110.0, 165.0, 220.0, 275.0], 4.0, 0.0)
	_make("collapsed_hum_loop", [55.0, 77.75, 116.5, 155.5, 233.25], 7.0, 0.85)
	quit()


func _make(id: String, partials: Array, beat: float, drop: float) -> void:
	var n := RATE * SEC
	var mix := [PackedFloat32Array(), PackedFloat32Array()]
	var peak := 0.0
	for side in 2:
		mix[side].resize(n)
		for i in n:
			var t := float(i) / RATE
			var v := 0.0
			for k in partials.size():
				var f: float = partials[k] + (side - 0.5) * beat
				var swell := 0.65 + 0.35 * sin(TAU * (float(k % 3 + 1) / SEC) * t + k * 1.9)
				v += sin(TAU * f * t + k) * swell / (1.0 + 0.55 * k)
			var gap := sin(TAU * 3.0 / SEC * t) * sin(TAU * 5.0 / SEC * t)   # uneven, but it loops
			v *= 1.0 - drop * smoothstep(0.35, 0.75, gap)
			mix[side][i] = v
			peak = maxf(peak, absf(v))
	var data := PackedByteArray()
	data.resize(n * 4)
	for i in n:
		for side in 2:
			data.encode_s16(i * 4 + side * 2, int(mix[side][i] / peak * 0.7 * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = true
	w.data = data
	print("%s: %s" % [id, error_string(w.save_to_wav("res://assets/audio/ancient/%s.wav" % id))])
