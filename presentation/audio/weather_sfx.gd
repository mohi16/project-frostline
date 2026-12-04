# Let the script release its cached loop during shutdown instead of keeping it alive indefinitely.
@static_unload
class_name WeatherSfx
extends RefCounted
## Original, filtered-noise wind placeholder. Cached once; no assets or external dependencies.

const SECONDS: float = 4.0
const CROSSFADE_SECONDS: float = 0.25
const FILTER_WEIGHT: float = 0.08
const SEED: int = 617

static var _wind: AudioStreamWAV


static func wind_loop() -> AudioStreamWAV:
	if _wind != null:
		return _wind
	var count: int = roundi(SECONDS * PlaceholderSfx.MIX_RATE)
	var overlap: int = roundi(CROSSFADE_SECONDS * PlaceholderSfx.MIX_RATE)
	var samples: PackedFloat32Array = PackedFloat32Array()
	samples.resize(count)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	var filtered: float = 0.0
	for i: int in count:
		filtered = lerpf(filtered, rng.randf_range(-1.0, 1.0), FILTER_WEIGHT)
		var breath: float = 0.75 + 0.25 * sin(TAU * i / float(count))
		samples[i] = filtered * breath
	for i: int in overlap:
		var at: int = count - overlap + i
		samples[at] = lerpf(samples[at], samples[i], float(i) / (overlap - 1))
	var data: PackedByteArray = PackedByteArray()
	data.resize(count * 2)
	for i: int in count:
		data.encode_s16(i * 2, roundi(samples[i] * PlaceholderSfx.AMPLITUDE))
	_wind = AudioStreamWAV.new()
	_wind.format = AudioStreamWAV.FORMAT_16_BITS
	_wind.mix_rate = PlaceholderSfx.MIX_RATE
	_wind.data = data
	_wind.loop_mode = AudioStreamWAV.LOOP_FORWARD
	# Tail blends into the opening; resume just after that opening for a continuous seam.
	_wind.loop_begin = overlap
	_wind.loop_end = count
	return _wind
