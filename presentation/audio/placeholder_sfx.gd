class_name PlaceholderSfx
extends RefCounted
## Procedurally generated placeholder sounds: no audio files or licences needed until Phase 13.

const MIX_RATE: int = 22050
const NOISE_SEED: int = 7
const AMPLITUDE: float = 30000.0
## Fade-in that removes the click at the start of a sound.
const ATTACK_SECONDS: float = 0.003


## A tone sweeping from start_hz to end_hz, mixed with noise (0..1), decaying exponentially.
static func make(start_hz: float, end_hz: float, seconds: float, noise: float, decay: float) -> AudioStreamWAV:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = NOISE_SEED
	var count: int = int(seconds * MIX_RATE)
	var attack: float = ATTACK_SECONDS * MIX_RATE
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	var phase: float = 0.0
	for i: int in count:
		var t: float = float(i) / count
		phase += TAU * lerpf(start_hz, end_hz, t) / MIX_RATE
		var sample: float = lerpf(sin(phase), rng.randf_range(-1.0, 1.0), noise)
		sample *= exp(-decay * t) * minf(1.0, i / attack)
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * AMPLITUDE))
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.stereo = false
	stream.data = data
	return stream
