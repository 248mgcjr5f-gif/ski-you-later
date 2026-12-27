class_name Synth
## Clean tones made in code: the start clock and the finish chime.

const RATE := 22050


static func beep(hz: float, seconds: float) -> AudioStreamWAV:
	var raw := PackedFloat32Array()
	raw.resize(int(seconds * RATE))
	for i in raw.size():
		var t := float(i) / RATE
		raw[i] = sin(TAU * hz * t) * 0.5 * minf(1.0, minf(t * 200.0, (seconds - t) * 30.0))
	return _to_wav(raw)


static func _to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav
