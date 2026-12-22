class_name SfxSynth
extends RefCounted
## Makes retro sound effects from a few numbers (assets/audio/sfx.json), sfxr-style: one
## oscillator with a pitch slide, an optional pitch jump, vibrato, some noise, and a
## volume envelope. No audio files: every sound is built at startup.
##
## Keys (all optional except freq): wave ("square", "triangle", "saw", "sine", "noise"),
## freq and freqEnd (Hz, slides between them), duty (square width, 0-1), attack, sustain
## and decay (s), volume (0-1), vibrato (depth as a fraction of the pitch) and vibratoRate
## (Hz), noise (0-1, mixed in), step and stepAt (multiply the pitch by step after stepAt s),
## lowpass (Hz: takes away what is higher, twice over, so noise becomes the soft rush of water
## instead of a crackle) and lowpassPeak (Hz it opens up to as the sound swells to its loudest),
## rate (samples per second; soft sounds need fewer, which makes them quicker to build).
##
## A sound can also be put together from others: layers is a list of sounds as above, each
## with at (s, when it starts), times and every (s) to repeat it, and fade (each repeat's
## volume as a share of the one before). The whole then only has its own volume and rate.
## variants (read by [SoundFx]) makes that many versions with other noise, for sounds heard
## over and over like footsteps.

const MIX_RATE := 22050


## The sound's samples, -1..1. [param seed_value] makes the noise repeatable.
static func samples(p: Dictionary, seed_value: int = 1) -> PackedFloat32Array:
	if p.has("layers"):
		return _mix(p, seed_value)
	var wave := str(p.get("wave", "square"))
	var f0 := float(p.get("freq", 440.0))
	var f1 := float(p.get("freqEnd", f0))
	var duty := float(p.get("duty", 0.5))
	var attack := float(p.get("attack", 0.0))
	var sustain := float(p.get("sustain", 0.05))
	var decay := float(p.get("decay", 0.1))
	var volume := float(p.get("volume", 0.5))
	var vib := float(p.get("vibrato", 0.0))
	var vib_rate := float(p.get("vibratoRate", 0.0))
	var noise_mix := float(p.get("noise", 0.0))
	var step := float(p.get("step", 1.0))
	var step_at := float(p.get("stepAt", -1.0))
	var length := attack + sustain + decay
	var rate := mix_rate(p)
	var low := float(p.get("lowpass", 0.0))
	var low_peak := float(p.get("lowpassPeak", low))
	var soft := 0.0
	var softer := 0.0
	var loudest := 0.0001
	var n := maxi(1, roundi(length * rate))
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var phase := 0.0
	var held := rng.randf_range(-1.0, 1.0)
	for i: int in n:
		var t := float(i) / rate
		var k := t / length
		# Exponential slide sounds even to the ear (an octave per equal stretch of time).
		var f := f0 * pow(f1 / f0, k) if f0 > 0.0 and f1 > 0.0 else lerpf(f0, f1, k)
		if step_at >= 0.0 and t >= step_at:
			f *= step
		if vib > 0.0:
			f *= 1.0 + vib * sin(TAU * vib_rate * t)
		var before := phase
		phase = fposmod(phase + f / rate, 1.0)
		if phase < before:
			held = rng.randf_range(-1.0, 1.0)
		var v := _osc(wave, phase, duty, held)
		if noise_mix > 0.0:
			v = lerpf(v, rng.randf_range(-1.0, 1.0), noise_mix)
		var env := _envelope(t, attack, sustain, decay)
		if low > 0.0:
			# Swells and dies away in a curve; the volume is evened out below.
			env = env * env * (3.0 - 2.0 * env)
			var pass_share := 1.0 - exp(-TAU * lerpf(low, low_peak, env) / rate)
			soft += (v - soft) * pass_share
			softer += (soft - softer) * pass_share
			v = softer
			loudest = maxf(loudest, absf(v) * env)
		out[i] = v * volume * env
	if low > 0.0:
		for i: int in n:
			out[i] /= loudest
	return out


## The layers of [param p] on top of each other.
static func _mix(p: Dictionary, seed_value: int) -> PackedFloat32Array:
	var rate := mix_rate(p)
	var volume := float(p.get("volume", 1.0))
	var out := PackedFloat32Array()
	var layers: Array = p["layers"]
	for k: int in layers.size():
		var layer: Dictionary = (layers[k] as Dictionary).duplicate()
		layer["rate"] = rate
		var gain := volume
		for i: int in maxi(1, int(layer.get("times", 1))):
			# Every repeat has noise of its own.
			var s := samples(layer, seed_value * 1000 + k * 100 + i)
			var from := roundi((float(layer.get("at", 0.0)) + i * float(layer.get("every", 0.0))) * rate)
			if out.size() < from + s.size():
				out.resize(from + s.size())
			for j: int in s.size():
				out[from + j] += s[j] * gain
			gain *= float(layer.get("fade", 1.0))
	return out


static func mix_rate(p: Dictionary) -> int:
	return int(p.get("rate", MIX_RATE))


## The sound as a stream Godot can play (16-bit mono).
static func stream(p: Dictionary, seed_value: int = 1) -> AudioStreamWAV:
	var s := samples(p, seed_value)
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i: int in s.size():
		data.encode_s16(i * 2, clampi(roundi(s[i] * 32767.0), -32768, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = mix_rate(p)
	w.stereo = false
	w.data = data
	return w


static func _osc(wave: String, phase: float, duty: float, held: float) -> float:
	match wave:
		"triangle":
			return 1.0 - 4.0 * absf(phase - 0.5)
		"saw":
			return 2.0 * phase - 1.0
		"sine":
			return sin(TAU * phase)
		"noise":
			# Sample-and-hold noise: a new random level every cycle, so pitch still matters.
			return held
	return 1.0 if phase < duty else -1.0


static func _envelope(t: float, attack: float, sustain: float, decay: float) -> float:
	if t < attack:
		return t / attack
	if t < attack + sustain:
		return 1.0
	if decay <= 0.0:
		return 0.0
	return clampf(1.0 - (t - attack - sustain) / decay, 0.0, 1.0)
