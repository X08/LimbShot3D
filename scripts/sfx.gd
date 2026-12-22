extends Node3D
## Positional sound effects with distance-based volume. A pool of AudioStreamPlayer3D
## nodes is reused so rapid fire never allocates. Put gunshot / pistol / reload files in
## res://audio/ (wav, ogg or mp3); placeholders are synthesized when they are missing.

const POOL := 24
const EXTS := ["wav", "ogg", "mp3"]

var pool: Array = []
var next := 0
var streams := {}
var steps: Array = []     # footstep clips (audio/steps/stepNN.*), picked at random
var last_step := -1
var custom := {}          # which sounds came from the user's files


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for n in ["gunshot", "pistol", "reload"]:
		var s = _load(n)
		custom[n] = s != null
		streams[n] = s
	for i in range(1, 33):
		var st = _load("steps/step%02d" % i)
		if st != null:
			steps.append(st)
	if streams.gunshot == null: streams.gunshot = _synth_shot(0.28, 1.0)
	if streams.pistol == null: streams.pistol = streams.gunshot if custom.gunshot else _synth_shot(0.2, 1.6)
	if streams.reload == null: streams.reload = _synth_reload()
	for i in POOL:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = 10.0
		p.max_distance = 150.0
		p.max_polyphony = 1
		add_child(p)
		pool.append(p)


func _load(base: String) -> AudioStream:
	for e in EXTS:
		var path := "res://audio/%s.%s" % [base, e]
		if ResourceLoader.exists(path):
			var r = load(path)
			if r is AudioStream:
				return r
	return null


func play(name: String, pos: Vector3, pitch: float = 1.0, vol_db: float = 0.0, unit: float = 10.0, max_d: float = 150.0, stream: AudioStream = null) -> void:
	var s: AudioStream = stream if stream != null else streams.get(name)
	if s == null or pool.is_empty():
		return
	var p: AudioStreamPlayer3D = pool[next]
	next = (next + 1) % pool.size()
	p.unit_size = unit
	p.max_distance = max_d
	p.stream = s
	p.global_position = pos
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.volume_db = vol_db
	p.play()


func shot(pos: Vector3, pistol: bool) -> void:
	if pistol:
		play("pistol", pos, 1.0 if custom.pistol else 1.0, -2.0)
		if not custom.pistol and custom.gunshot:
			pool[(next + pool.size() - 1) % pool.size()].pitch_scale = 1.25 * randf_range(0.97, 1.03)
	else:
		play("gunshot", pos)


## A random footstep from your recording, never the same clip twice in a row. Footsteps carry
## much less far than gunfire.
func step(pos: Vector3, vol_db: float = 0.0) -> void:
	if steps.is_empty():
		return
	var i := randi() % steps.size()
	if steps.size() > 1:
		while i == last_step:
			i = randi() % steps.size()
	last_step = i
	play("step", pos, randf_range(0.93, 1.07), vol_db - 12.0, 4.0, 45.0, steps[i])


func reload(pos: Vector3) -> void:
	play("reload", pos, 1.0, -11.0)


# ---- placeholder synthesis
func _wav(samples: PackedFloat32Array, rate: int = 22050) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func _synth_shot(dur: float, pitch: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(dur * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * 22.0 / dur * 0.3) * exp(-t * 9.0)
		lp += (randf_range(-1.0, 1.0) - lp) * 0.45
		var thump := sin(TAU * 90.0 * pitch * t) * exp(-t * 30.0)
		out[i] = (lp * 0.8 + thump * 0.6) * env
	return _wav(out, rate)


func _synth_reload() -> AudioStreamWAV:
	var rate := 22050
	var n := int(0.9 * rate)
	var out := PackedFloat32Array()
	out.resize(n)
	for click in [[0.05, 700.0], [0.45, 420.0], [0.75, 900.0]]:
		var start := int(float(click[0]) * rate)
		for i in int(0.06 * rate):
			if start + i >= n: break
			var t := float(i) / rate
			out[start + i] += (sin(TAU * float(click[1]) * t) * 0.5 + randf_range(-0.3, 0.3)) * exp(-t * 70.0)
	return _wav(out, rate)
