class_name Synth
## Placeholder sounds made in code, so the game has audio before any files
## exist. Swap each one for a recorded AudioStream when you have it.

const RATE := 22050
static var _cache := {}


## Looping filtered noise. brightness near 0 = rumble, near 1 = hiss.
static func noise_loop(seconds: float, brightness: float, seed_value: int) -> AudioStreamWAV:
	var key := "noise_%s_%s_%s" % [seconds, brightness, seed_value]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := int(seconds * RATE)
	var fade := int(0.25 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(count + fade)
	var low := 0.0
	for i in raw.size():
		low += (rng.randf_range(-1.0, 1.0) - low) * brightness
		raw[i] = low
	# Blend the tail into the head so the loop point cannot be heard.
	for i in fade:
		var t := float(i) / fade
		raw[i] = raw[i] * sqrt(t) + raw[count + i] * sqrt(1.0 - t)
	raw.resize(count)
	_cache[key] = _to_wav(raw, true)
	return _cache[key]


static func crowd() -> AudioStreamWAV:
	if _cache.has("crowd"):
		return _cache["crowd"]
	# Many detuned, slowly swelling voices over a noise bed.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seconds := 4.0
	var raw := PackedFloat32Array()
	raw.resize(int(seconds * RATE))
	for v in 14:
		# Whole cycles per loop keep the loop seamless.
		var hz := roundf(rng.randf_range(170.0, 620.0) * seconds) / seconds
		var swell := float(rng.randi_range(1, 5)) / seconds
		var phase := rng.randf() * TAU
		for i in raw.size():
			var t := float(i) / RATE
			raw[i] += sin(TAU * hz * t + 2.5 * sin(TAU * swell * 2.0 * t)) * (0.5 + 0.5 * sin(TAU * swell * t + phase)) * 0.05
	var bed := RandomNumberGenerator.new()
	bed.seed = 8
	var low := 0.0
	for i in raw.size():
		low += (bed.randf_range(-1.0, 1.0) - low) * 0.25
		raw[i] += low * 0.5
	_cache["crowd"] = _to_wav(raw, true)
	return _cache["crowd"]


## Looping roar for crowds close to the racers: brighter and denser.
static func cheer() -> AudioStreamWAV:
	if _cache.has("cheer"):
		return _cache["cheer"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var seconds := 3.0
	var raw := PackedFloat32Array()
	raw.resize(int(seconds * RATE))
	for v in 18:
		var hz := roundf(rng.randf_range(320.0, 1100.0) * seconds) / seconds
		var swell := float(rng.randi_range(1, 6)) / seconds
		var phase := rng.randf() * TAU
		for i in raw.size():
			var t := float(i) / RATE
			raw[i] += sin(TAU * hz * t + 5.0 * sin(TAU * swell * t + phase)) * (0.6 + 0.4 * sin(TAU * swell * t)) * 0.035
	var high := 0.0
	for i in raw.size():
		var n := rng.randf_range(-1.0, 1.0)
		high += (n - high) * 0.5
		raw[i] += high * 0.28
	_cache["cheer"] = _to_wav(raw, true)
	return _cache["cheer"]


## A falling "ohh" for crashes.
static func gasp() -> AudioStreamWAV:
	if _cache.has("gasp"):
		return _cache["gasp"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var seconds := 1.6
	var raw := PackedFloat32Array()
	raw.resize(int(seconds * RATE))
	for v in 12:
		var hz := rng.randf_range(210.0, 480.0)
		var late := rng.randf() * 0.12
		var angle := 0.0
		for i in raw.size():
			var t := float(i) / RATE - late
			if t < 0.0:
				continue
			angle += TAU * hz * (1.0 - 0.28 * t / seconds) / RATE
			raw[i] += (sin(angle) + 0.4 * sin(angle * 2.0)) * minf(t * 12.0, 1.0) * exp(-t * 2.4) * 0.07
	_cache["gasp"] = _to_wav(raw, false)
	return _cache["gasp"]


static func beep(hz: float, seconds: float) -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	raw.resize(int(seconds * RATE))
	for i in raw.size():
		var t := float(i) / RATE
		raw[i] = sin(TAU * hz * t) * 0.5 * minf(1.0, minf(t * 200.0, (seconds - t) * 30.0))
	return _to_wav(raw, false)


## Low thump plus a burst of noise. Used for landings, bumps and crashes.
static func thud(seconds: float, hz: float, grit: float) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var raw := PackedFloat32Array()
	raw.resize(int(seconds * RATE))
	var low := 0.0
	for i in raw.size():
		var t := float(i) / RATE
		var decay := exp(-t * 7.0 / seconds)
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.4
		raw[i] = (sin(TAU * hz * t * (1.0 - 0.3 * t)) * 0.7 + low * grit) * decay
	return _to_wav(raw, false)


static func _to_wav(samples: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples.size()
	return wav
