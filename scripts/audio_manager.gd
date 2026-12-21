extends Node

# VETA E6 — synthesized audio.
#
# Every sound in the slice is generated at runtime into an AudioStreamWAV
# (mono PCM 16-bit, 44.1 kHz). There are no samples, no imported streams and no
# third-party audio assets: envelopes, sines, squares and filtered noise only.
#
# Buses: Master (index 0, built by Godot), Music and SFX. The music bed is a
# 16 s industrial loop at 75 BPM (20 beats); it is ducked 6 dB while an alert or
# an end screen is up.
#
# This autoload is registered in project.godot, so `AudioManager` is available
# globally. `M` toggles the Master mute and `+` / `-` move the Master level in
# 10% steps. E7 adds the per-bus levels behind the settings panel, mute that
# remembers the previous master volume, and persistence in user://settings.cfg.

const SAMPLE_RATE := 44100
const BUS_MASTER := "Master"
const BUS_MUSIC := "Music"
const BUS_SFX := "SFX"

# E7 settings live in the user folder, never next to the project.
const SETTINGS_PATH := "user://settings.cfg"
const FULL_PERCENT := 100.0

const NAME_CLICK := "hud_click"
const NAME_BUILD := "build_complete"
const NAME_DRILL := "drill_loop"
const NAME_TANK := "tank_shot"
const NAME_ARTILLERY := "artillery_shot"
const NAME_DEATH := "unit_death"
const NAME_ALARM := "wave_alarm"
const NAME_VICTORY := "victory"
const NAME_DEFEAT := "defeat"
const NAME_AMBIENT := "ambient_loop"

# The nine effects listed in docs/E6-AUDIO.md, in trigger order.
const SFX_NAMES := [
	NAME_CLICK,
	NAME_BUILD,
	NAME_DRILL,
	NAME_TANK,
	NAME_ARTILLERY,
	NAME_DEATH,
	NAME_ALARM,
	NAME_VICTORY,
	NAME_DEFEAT,
]

const DUCK_DB := -6.0
const MUSIC_DB := -5.0
const SFX_POOL_SIZE := 8
const STEP_STEPS := 10

signal mute_changed(muted: bool)
signal master_changed(level: int)

# Generated streams keyed by name. Built once per process: the autoload lives
# longer than any scene, so a restart never re-synthesizes.
var streams: Dictionary = {}
var muted: bool = false
# Master level in tenths: 10 = 0 dB, 0 = silent.
var master_level: int = STEP_STEPS
# E7 mixer levels, 0..100. Master maps onto master_level; Music and SFX are
# independent bus gains applied on top of the music bed's -5 dB.
var music_percent: float = FULL_PERCENT
var sfx_percent: float = FULL_PERCENT
# Level the mute button must restore; mute never overwrites it with zero.
var _pre_mute_master: int = STEP_STEPS
# True while the pause screen holds the bed back and all one-shots are cut.
var game_paused: bool = false
var current_loop: String = ""
# Instrumentation for the headless tests and for HUD feedback.
var last_sfx: String = ""
var sfx_count: int = 0

var music_player: AudioStreamPlayer
var loop_player: AudioStreamPlayer

var _sfx_players: Array = []
var _next_player: int = 0
var _music_bus: int = -1
var _sfx_bus: int = -1
var _master_bus: int = -1
var _duck_timer: float = 0.0
var _ducked: bool = false
# Headless runs use the dummy audio driver: playback state is simulated so the
# suite exercises the same API without an audio device.
var _headless: bool = false

func _ready() -> void:
	# Keep mute and volume working while the tree is paused on an end screen.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_headless = DisplayServer.get_name() == "headless"
	_ensure_buses()
	_ensure_players()
	_ensure_streams()
	load_settings()
	print("Audio: %d synthesized streams, buses Master/Music/SFX" % streams.size())

# --- buses ---------------------------------------------------------------

func _ensure_buses() -> void:
	_master_bus = AudioServer.get_bus_index(BUS_MASTER)
	if _master_bus < 0:
		_master_bus = 0
		AudioServer.set_bus_name(0, BUS_MASTER)
	_music_bus = _ensure_bus(BUS_MUSIC)
	_sfx_bus = _ensure_bus(BUS_SFX)
	_apply_master()
	_apply_sfx_volume()

func _ensure_bus(bus_name: String) -> int:
	var index := AudioServer.get_bus_index(bus_name)
	if index >= 0:
		return index
	index = AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, BUS_MASTER)
	return index

func _ensure_players() -> void:
	music_player = AudioStreamPlayer.new()
	music_player.name = "MusicPlayer"
	music_player.bus = BUS_MUSIC
	music_player.volume_db = 0.0
	add_child(music_player)

	loop_player = AudioStreamPlayer.new()
	loop_player.name = "LoopPlayer"
	loop_player.bus = BUS_SFX
	loop_player.volume_db = -8.0
	add_child(loop_player)

	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer%d" % i
		player.bus = BUS_SFX
		add_child(player)
		_sfx_players.append(player)

# --- playback ------------------------------------------------------------

func play_sfx(sfx_name: String) -> bool:
	if not streams.has(sfx_name):
		return false
	if _sfx_players.is_empty():
		return false
	var player: AudioStreamPlayer = _sfx_players[_next_player]
	_next_player = (_next_player + 1) % _sfx_players.size()
	player.stream = streams[sfx_name]
	if not _headless:
		player.play()
	last_sfx = sfx_name
	sfx_count += 1
	return true

func play_loop(loop_name: String) -> bool:
	if not streams.has(loop_name):
		return false
	# Restarting an already playing loop would click; a loop change does stop
	# the previous one first.
	if loop_player.playing and current_loop == loop_name:
		return true
	loop_player.stop()
	loop_player.stream = streams[loop_name]
	if not _headless:
		loop_player.play()
	current_loop = loop_name
	return true

func stop_loop() -> void:
	loop_player.stop()
	current_loop = ""

# Pause cuts every one-shot and the extraction loop; the music bed ducks.
func stop_all_sfx() -> void:
	for player in _sfx_players:
		player.stop()

func set_game_paused(value: bool) -> void:
	game_paused = value
	if value:
		stop_loop()
		stop_all_sfx()
		set_ducked(true)
	else:
		clear_duck()

func play_music() -> void:
	if not streams.has(NAME_AMBIENT):
		return
	if not _headless and music_player.playing:
		return
	music_player.stream = streams[NAME_AMBIENT]
	if not _headless:
		music_player.play()

func stop_music() -> void:
	music_player.stop()

func duck_seconds(seconds: float) -> void:
	if seconds <= 0.0:
		return
	_duck_timer = maxf(_duck_timer, seconds)
	_apply_music_volume()

func set_ducked(ducked: bool) -> void:
	_ducked = ducked
	_apply_music_volume()

func clear_duck() -> void:
	_duck_timer = 0.0
	_ducked = false
	_apply_music_volume()

func is_music_ducked() -> bool:
	return _ducked or _duck_timer > 0.0

func _apply_music_volume() -> void:
	if _music_bus < 0:
		return
	var linear := clampf(music_percent / FULL_PERCENT, 0.0, 1.0)
	var db := MUSIC_DB + linear_to_db(maxf(linear, 0.0001))
	if is_music_ducked():
		db += DUCK_DB
	AudioServer.set_bus_volume_db(_music_bus, db)

func _apply_sfx_volume() -> void:
	if _sfx_bus < 0:
		return
	var linear := clampf(sfx_percent / FULL_PERCENT, 0.0, 1.0)
	AudioServer.set_bus_volume_db(_sfx_bus, linear_to_db(maxf(linear, 0.0001)))

# --- mute / master -------------------------------------------------------

func toggle_mute() -> bool:
	set_muted(not muted)
	# The quick mute key is still a setting: it must survive a restart.
	save_settings()
	return muted

func set_muted(value: bool) -> void:
	if value:
		# Remember the level the player actually had, so unmuting is a restore
		# and not a jump to full volume.
		if not muted and master_level > 0:
			_pre_mute_master = master_level
		muted = true
	else:
		if master_level == 0:
			master_level = clampi(_pre_mute_master, 1, STEP_STEPS)
		muted = false
	_apply_master()
	mute_changed.emit(muted)

# `step` is a number of 10% steps: +1 is louder, -1 quieter.
func adjust_master(step: int) -> int:
	master_level = clampi(master_level + step, 0, STEP_STEPS)
	muted = master_level == 0
	if master_level > 0:
		_pre_mute_master = master_level
	_apply_master()
	master_changed.emit(master_level)
	return master_level

func master_percent() -> int:
	return master_level * 100 / STEP_STEPS

# Slider entry point: 0..100 for any of the three buses.
func set_bus_percent(bus_name: String, percent: float) -> void:
	var value := clampf(percent, 0.0, FULL_PERCENT)
	match bus_name:
		BUS_MASTER:
			master_level = clampi(int(round(value / 10.0)), 0, STEP_STEPS)
			if master_level > 0:
				_pre_mute_master = master_level
			muted = master_level == 0
			_apply_master()
			master_changed.emit(master_level)
		BUS_MUSIC:
			music_percent = value
			_apply_music_volume()
		BUS_SFX:
			sfx_percent = value
			_apply_sfx_volume()

func percent_of(bus_name: String) -> float:
	match bus_name:
		BUS_MASTER:
			return float(master_percent())
		BUS_MUSIC:
			return music_percent
		BUS_SFX:
			return sfx_percent
	return 0.0

# --- persistence ---------------------------------------------------------

func save_settings(path: String = SETTINGS_PATH) -> int:
	var config := ConfigFile.new()
	config.set_value("audio", "master", master_percent())
	config.set_value("audio", "music", int(round(music_percent)))
	config.set_value("audio", "sfx", int(round(sfx_percent)))
	config.set_value("audio", "muted", muted)
	return config.save(path)

func load_settings(path: String = SETTINGS_PATH) -> bool:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return false
	var master_value := clampi(int(config.get_value("audio", "master", 100)), 0, 100)
	master_level = clampi(int(round(float(master_value) / 10.0)), 0, STEP_STEPS)
	music_percent = clampf(float(config.get_value("audio", "music", 100)), 0.0, FULL_PERCENT)
	sfx_percent = clampf(float(config.get_value("audio", "sfx", 100)), 0.0, FULL_PERCENT)
	muted = bool(config.get_value("audio", "muted", false))
	if master_level > 0:
		_pre_mute_master = master_level
	_apply_master()
	_apply_music_volume()
	_apply_sfx_volume()
	return true

func _apply_master() -> void:
	if _master_bus < 0:
		return
	AudioServer.set_bus_mute(_master_bus, muted)
	var linear := float(master_level) / float(STEP_STEPS)
	AudioServer.set_bus_volume_db(_master_bus, linear_to_db(maxf(linear, 0.0001)))

func master_label() -> String:
	if muted:
		return "MUDO"
	return "%d%%" % (master_level * 100 / STEP_STEPS)

func _process(delta: float) -> void:
	if _duck_timer <= 0.0:
		return
	_duck_timer = maxf(_duck_timer - delta, 0.0)
	if _duck_timer == 0.0:
		_apply_music_volume()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_M:
			toggle_mute()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			adjust_master(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			adjust_master(-1)

# Active playbacks keep their stream alive past tree teardown; stopping and
# dropping the references keeps the exit clean.
func _exit_tree() -> void:
	for player in _sfx_players:
		player.stop()
		player.stream = null
	if loop_player != null:
		loop_player.stop()
		loop_player.stream = null
	if music_player != null:
		music_player.stop()
		music_player.stream = null
	streams.clear()

# --- generation ----------------------------------------------------------

func _ensure_streams() -> void:
	if not streams.is_empty():
		return
	streams[NAME_CLICK] = _build_click()
	streams[NAME_BUILD] = _build_complete()
	streams[NAME_DRILL] = _build_drill_loop()
	streams[NAME_TANK] = _build_tank_shot()
	streams[NAME_ARTILLERY] = _build_artillery_shot()
	streams[NAME_DEATH] = _build_death()
	streams[NAME_ALARM] = _build_alarm()
	streams[NAME_VICTORY] = _build_victory()
	streams[NAME_DEFEAT] = _build_defeat()
	streams[NAME_AMBIENT] = _build_ambient()

func stream_names() -> Array:
	return streams.keys()

func _frames(seconds: float) -> int:
	return int(round(seconds * float(SAMPLE_RATE)))

# Mono 16-bit PCM. Loop metadata is set here so every looped stream carries a
# valid loop_end (in frames) instead of relying on the default 0.
func _to_stream(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in range(samples.size()):
		var value := clampf(samples[i], -1.0, 1.0)
		data.encode_s16(i * 2, int(round(value * 32767.0)))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = samples.size()
	return stream

func _blank(seconds: float) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(_frames(seconds))
	return samples

# Short linear fades so a stream neither starts nor ends on a hard step.
func _fade_edges(samples: PackedFloat32Array, fade_in: float = 0.003, fade_out: float = 0.01) -> void:
	var total := samples.size()
	var in_frames := mini(_frames(fade_in), total)
	var out_frames := mini(_frames(fade_out), total)
	for i in range(in_frames):
		samples[i] *= float(i) / float(maxi(in_frames, 1))
	for i in range(out_frames):
		var index := total - 1 - i
		if index < 0:
			break
		samples[index] *= float(i) / float(maxi(out_frames, 1))

func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

# --- effects -------------------------------------------------------------

# 40 ms HUD tick: a bright short blip plus a 2 ms noise transient.
func _build_click() -> AudioStreamWAV:
	var samples := _blank(0.04)
	var rng := _rng(1001)
	var phase := 0.0
	var dt := 1.0 / float(SAMPLE_RATE)
	for i in range(samples.size()):
		var t := float(i) * dt
		phase += TAU * 1900.0 * dt
		var env := exp(-t / 0.009)
		var crackle := rng.randf_range(-1.0, 1.0) * exp(-t / 0.0025) * 0.18
		samples[i] = (sin(phase) * 0.45 + sin(phase * 0.5) * 0.2) * env + crackle
	_fade_edges(samples, 0.0005, 0.004)
	return _to_stream(samples)

# 180 ms ascending metallic hit: two inharmonic partials sweeping up an octave.
func _build_complete() -> AudioStreamWAV:
	var samples := _blank(0.18)
	var rng := _rng(1002)
	var phase_a := 0.0
	var phase_b := 0.0
	var dt := 1.0 / float(SAMPLE_RATE)
	var duration := 0.18
	for i in range(samples.size()):
		var t := float(i) * dt
		var sweep := 330.0 * pow(2.0, t / duration)
		phase_a += TAU * sweep * dt
		phase_b += TAU * sweep * 2.04 * dt
		var env := exp(-t / 0.06)
		var attack := clampf(t / 0.004, 0.0, 1.0)
		var transient := rng.randf_range(-1.0, 1.0) * exp(-t / 0.006) * 0.22
		samples[i] = (sin(phase_a) * 0.4 + sin(phase_b) * 0.18) * env * attack + transient
	_fade_edges(samples, 0.002, 0.03)
	return _to_stream(samples)

# 1 s drill loop: 70 Hz pulse with a 4 Hz tremolo plus filtered rumble. Both
# modulators complete a whole number of cycles in the second, so the loop point
# is seamless.
func _build_drill_loop() -> AudioStreamWAV:
	var samples := _blank(1.0)
	var rng := _rng(1003)
	var low := 0.0
	var dt := 1.0 / float(SAMPLE_RATE)
	for i in range(samples.size()):
		var t := float(i) * dt
		var tremolo := 0.62 + 0.38 * sin(TAU * 4.0 * t)
		var thump := sin(TAU * 70.0 * t) * 0.5 + sin(TAU * 140.0 * t) * 0.18
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.02
		samples[i] = thump * tremolo * 0.5 + low * 0.28
	return _to_stream(samples, true)

# 120 ms dry cannon: noise crack over a short pitch-dropping thump.
func _build_tank_shot() -> AudioStreamWAV:
	var samples := _blank(0.12)
	var rng := _rng(1004)
	var phase := 0.0
	var dt := 1.0 / float(SAMPLE_RATE)
	for i in range(samples.size()):
		var t := float(i) * dt
		var pitch := 110.0 - 42.0 * (t / 0.12)
		phase += TAU * pitch * dt
		var body := sin(phase) * exp(-t / 0.024) * 0.6
		var crack := rng.randf_range(-1.0, 1.0) * exp(-t / 0.014) * 0.5
		samples[i] = body + crack
	_fade_edges(samples, 0.001, 0.02)
	return _to_stream(samples)

# 300 ms artillery: deeper, longer and rougher than the tank gun.
func _build_artillery_shot() -> AudioStreamWAV:
	var samples := _blank(0.3)
	var rng := _rng(1005)
	var phase := 0.0
	var low := 0.0
	var dt := 1.0 / float(SAMPLE_RATE)
	for i in range(samples.size()):
		var t := float(i) * dt
		var pitch := 62.0 - 26.0 * (t / 0.3)
		phase += TAU * pitch * dt
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.08
		var body := sin(phase) * exp(-t / 0.09) * 0.72
		var blast := low * exp(-t / 0.06) * 0.7
		var crack := rng.randf_range(-1.0, 1.0) * exp(-t / 0.018) * 0.3
		samples[i] = body + blast + crack
	_fade_edges(samples, 0.001, 0.05)
	return _to_stream(samples)

# 400 ms explosion: noise with a fast drop plus a low rumble tail.
func _build_death() -> AudioStreamWAV:
	var samples := _blank(0.4)
	var rng := _rng(1006)
	var low := 0.0
	var dt := 1.0 / float(SAMPLE_RATE)
	for i in range(samples.size()):
		var t := float(i) * dt
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.05
		var noise := rng.randf_range(-1.0, 1.0) * exp(-t / 0.09) * 0.55
		var rumble := sin(TAU * 45.0 * t) * exp(-t / 0.2) * 0.4 + low * exp(-t / 0.25) * 0.5
		samples[i] = noise + rumble
	_fade_edges(samples, 0.001, 0.06)
	return _to_stream(samples)

# 600 ms two-tone alarm: four 150 ms segments, alternating high/low.
func _build_alarm() -> AudioStreamWAV:
	var samples := _blank(0.6)
	var dt := 1.0 / float(SAMPLE_RATE)
	var tones := [660.0, 880.0, 660.0, 880.0]
	var segment := 0.15
	for i in range(samples.size()):
		var t := float(i) * dt
		var index := mini(int(t / segment), tones.size() - 1)
		var local := t - float(index) * segment
		var freq: float = tones[index]
		var attack := clampf(local / 0.006, 0.0, 1.0)
		var release := clampf((segment - local) / 0.012, 0.0, 1.0)
		var phase := TAU * freq * local
		samples[i] = (sin(phase) * 0.5 + sin(phase * 3.0) * 0.12) * attack * release
	_fade_edges(samples, 0.002, 0.02)
	return _to_stream(samples)

# 1.2 s victory: C major arpeggio into a sustained chord.
func _build_victory() -> AudioStreamWAV:
	var samples := _blank(1.2)
	var dt := 1.0 / float(SAMPLE_RATE)
	var notes := [261.63, 329.63, 392.0, 523.25]
	var starts := [0.0, 0.16, 0.32, 0.48]
	var duration := 1.2
	for i in range(samples.size()):
		var t := float(i) * dt
		var value := 0.0
		for k in range(notes.size()):
			var local := t - float(starts[k])
			if local < 0.0:
				continue
			var freq: float = notes[k]
			var env := exp(-local / 0.55) * clampf(local / 0.008, 0.0, 1.0)
			value += sin(TAU * freq * local) * env * 0.15
			value += sin(TAU * freq * 2.0 * local) * env * 0.045
		samples[i] = value * clampf((duration - t) / 0.15, 0.0, 1.0)
	_fade_edges(samples, 0.002, 0.02)
	return _to_stream(samples)

# 1.4 s defeat: four falling low tones with a square undertone.
func _build_defeat() -> AudioStreamWAV:
	var samples := _blank(1.4)
	var dt := 1.0 / float(SAMPLE_RATE)
	var notes := [220.0, 174.61, 146.83, 110.0]
	var starts := [0.0, 0.35, 0.7, 1.0]
	var duration := 1.4
	for i in range(samples.size()):
		var t := float(i) * dt
		var value := 0.0
		for k in range(notes.size()):
			var local := t - float(starts[k])
			if local < 0.0:
				continue
			var freq: float = notes[k]
			var env := exp(-local / 0.6) * clampf(local / 0.01, 0.0, 1.0)
			var sine := sin(TAU * freq * local)
			value += (sine * 0.2 + signf(sine) * 0.05) * env
		samples[i] = value * clampf((duration - t) / 0.18, 0.0, 1.0)
	_fade_edges(samples, 0.002, 0.02)
	return _to_stream(samples)

# 16 s industrial ambient loop at 75 BPM (20 beats of 0.8 s):
# - low drone (55 Hz + fifth + octave), all integer cycles over 16 s;
# - metallic pulse on every beat, accented on the first of each 4-beat bar;
# - low-passed noise bed.
func _build_ambient() -> AudioStreamWAV:
	var duration := 16.0
	var samples := _blank(duration)
	var rng := _rng(20261221)
	var dt := 1.0 / float(SAMPLE_RATE)
	var beat := 0.8
	var pulse := 0.0
	var last_beat := -1
	var low := 0.0
	var low2 := 0.0
	for i in range(samples.size()):
		var t := float(i) * dt
		var breath := 0.78 + 0.22 * sin(TAU * t / 8.0)
		var drone := sin(TAU * 55.0 * t) * 0.30 \
			+ sin(TAU * 82.5 * t) * 0.15 \
			+ sin(TAU * 110.0 * t) * 0.07
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.02
		low2 += (low - low2) * 0.02

		var beat_index := int(t / beat)
		if beat_index != last_beat:
			last_beat = beat_index
			pulse = 1.0
		pulse *= 0.99991
		var accent := 1.3 if beat_index % 4 == 0 else 1.0
		var metallic := (sin(TAU * 330.0 * t) * 0.45 + sin(TAU * 495.0 * t) * 0.25) * pulse * accent * 0.13
		var kick := sin(TAU * 55.0 * t) * pulse * accent * 0.22

		samples[i] = drone * breath + metallic + kick + low2 * 0.5
	return _to_stream(samples, true)
