extends Node2D

const T = preload("res://src/tuning.gd")
const Fighter = preload("res://src/fighter.gd")
const View = preload("res://src/view.gd")
const Routes = preload("res://src/routes.gd")
const MobileControls = preload("res://src/mobile_controls.gd")
const NAMES = ["PASO DE LOS FAROLES", "BOSQUE DE LA CENIZA", "TEJADOS DE LA TORMENTA", "SANTUARIO DEL ECLIPSE"]
const BOSSES = ["GUARDIÁN DE BRONCE", "LA SOMBRA DEL BOSQUE", "MUJIN DE LA TORMENTA", "REGENTE DEL ECLIPSE"]
const WINDOW_SIZES := [Vector2i(1152,648), Vector2i(1280,720), Vector2i(1920,1080), Vector2i(800,450)]
const SETTINGS_FILE := "user://opciones.cfg"
const WAVES = [
	[["guard","guard"],["runner","guard","ranger"],["guard","duelist","ranger"],["heavy","duelist","boss"]],
	[["runner","duelist","ranger"],["duelist","ranger","runner"],["heavy","duelist","guard"],["ranger","heavy","duelist","boss"]],
	[["ranger","runner","guard"],["duelist","ranger","heavy","runner"],["heavy","ranger","duelist"],["runner","heavy","ranger","boss"]],
	[["heavy","ranger","runner"],["heavy","ranger","duelist","guard"],["duelist","heavy","runner","ranger"],["heavy","runner","duelist","ranger","boss"]]
]
const BOSS_PATTERNS = [["ram","sweep","melee"],["echo","shot","pulse"],["shot","rain","ram"],["sweep","echo","rain","pulse","ram"]]
const SOUND_NAMES = ["swing","jump","dive","hit","hit_heavy","hurt","down","warning","special","step","pickup","clear","menu","shot","dodge","clang","shuriken","guard","trap","boss","streak","evade"]

var hero
var world: CanvasLayer
var actors: Node2D
var view: Node2D
var mobile_mode := false
var mobile_controls: Node2D
var camera_x := 0.0
var stage := 0
var wave := 0
var enemies: Array = []
var projectiles: Array = []
var dangers: Array = []
var loot: Array = []
var visuals: Array = []
var pending: Array = []
var score := 0
var wave_score := 0
var best := 0
var bank := T.LIVES
var mode := "title"
var banner := 0.0
var active := false
var warmup := 0.0
var elapsed := 0.0
var sector_time := 0.0
var clear_bonus := 0
var combat_clock := 0.0
var terminal_clock := 0.0
var freeze := 0.0
var shake := 0.0
var hazard_clock := 0.0
var fps_limit := 120
var hero_style := 0
var quality := 3 # 0=bajo,1=medio,2=alto,3=auto
var effective_quality := 2
var perf_timer := 0.0
var perf_samples := 0
var perf_accum_ms := 0.0
var perf_slow := 0.0
var perf_good := 0.0
var auto_notice := 0.0
var res_index := 0
var mix_volume_db := 0.0
var submenu_return := "title"
var rate_banner := 0.0
var muted := false
var mute_lock := false
var qa_session := false
var no_save := false
var mix_bus := 0
var fullscreen := false
var music: AudioStreamPlayer
var tail: AudioStreamPlayer
var music_level := 0.0
var crossfade := 0.0
var duck := 0.0
var foot_index := 0
var air: AudioStreamPlayer
var music_id := ""
var focus := 20.0
var stars := T.SHURIKEN_CAP
var props: Array = []
var trap_memory: Dictionary = {}
var route_clock := 0.0
var string_hits := 0
var string_time := 0.0
var voice: Array[AudioStreamPlayer] = []
var impact_voices: Array[AudioStreamPlayer] = []
var next_impact_voice := 0
var last_impact_frame := -1
var clips := {}
var emitters: Array[CPUParticles2D] = []
var voice_cursor := 0
var rng := RandomNumberGenerator.new()
var stats := {"hits":0,"incoming":0,"kills":0,"dive":0,"combo":0,"finisher":0,"specials":0,"loot":0,"clears":0,"jumps":0,"shots":0,"hazards":0,"dodges":0,"shuriken":0,"stars_thrown":0,"secrets":0,"props":0,"raised_frames":0,"evaded":0}
var qa: Node
var actions: Array[String] = []
var run_direction := 0
var last_run_tap := 0
var last_run_tap_ms := 0
var run_tap_released := true
var scenery: Node2D
var panorama: Node2D
var ambient_motes: CPUParticles2D
var last_tick := -1
var _redraw_accum := 0.0
var effect_budget := 0
var sound_budget := 0
var previous_camera := 0.0
var render_origin := Vector2.ZERO
var camera_lift := 0.0
var last_mode := ""
var fade := 0.0
var stage_intro := 0.0
var kick := Vector2.ZERO

func _ready() -> void:
	mobile_mode = MobileControls.mobile_device()
	if mobile_mode:
		Input.emulate_mouse_from_touch = false
		Input.emulate_touch_from_mouse = false
	Engine.max_fps = fps_limit
	Input.use_accumulated_input = false
	fullscreen = DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var options := OS.get_cmdline_user_args()
	qa_session = OS.has_feature("editor") and options.has("--qa")
	no_save = qa_session or options.has("--no-save")
	mute_lock = options.has("--mute") or qa_session
	clear_input()
	bind("left", [KEY_LEFT, KEY_A])
	bind("right", [KEY_RIGHT, KEY_D])
	bind("up", [KEY_UP, KEY_W])
	bind("down", [KEY_DOWN, KEY_S])
	bind("attack", [KEY_Z, KEY_J, KEY_KP_0])
	bind("jump", [KEY_X, KEY_K, KEY_PERIOD, KEY_KP_PERIOD])
	bind("special", [KEY_C, KEY_L, KEY_KP_3])
	bind("dodge", [KEY_V, KEY_SHIFT, KEY_KP_1])
	bind("shuriken", [KEY_F, KEY_U, KEY_ENTER, KEY_KP_ENTER])
	rng.seed = 91872
	world = $Fondo
	actors = $Actores
	scenery = preload("res://src/scenery.gd").new()
	world.add_child(scenery)
	panorama = View.new()
	panorama.game = self
	panorama.background = true
	world.add_child(panorama)
	view = View.new()
	view.game = self
	$Interfaz.add_child(view)
	if mobile_mode:
		var controls_layer := CanvasLayer.new()
		controls_layer.layer = 25
		add_child(controls_layer)
		mobile_controls = MobileControls.new()
		mobile_controls.game = self
		controls_layer.add_child(mobile_controls)
	build_audio()
	make_ambient_motes()
	if not no_save:
		load_settings()
	AudioServer.set_bus_mute(0, muted or mute_lock)
	var data := ConfigFile.new()
	if data.load("user://partida.cfg") == OK:
		best = int(data.get_value("score","record",0))
	apply_quality()
	prepare_stage(0)
	mode = "title"
	set_music("menu")
	if qa_session:
		var runner = load("res://src/qa.gd")
		if runner != null:
			qa = runner.new()
			qa.game = self
			add_child(qa)

func make_ambient_motes() -> void:
	ambient_motes = CPUParticles2D.new()
	ambient_motes.amount = 42
	ambient_motes.lifetime = 5.0
	ambient_motes.preprocess = 5.0
	ambient_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	ambient_motes.emission_rect_extents = Vector2(330,95)
	ambient_motes.direction = Vector2(0.35,-1)
	ambient_motes.spread = 38
	ambient_motes.gravity = Vector2(6,4)
	ambient_motes.initial_velocity_min = 4
	ambient_motes.initial_velocity_max = 15
	ambient_motes.scale_amount_min = 0.8
	ambient_motes.scale_amount_max = 2.2
	ambient_motes.color = Color(1.0,0.82,0.58,0.55)
	add_child(ambient_motes)

func bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action,event)

func clear_input() -> void:
	if is_instance_valid(mobile_controls):
		mobile_controls.reset_touch()
	actions.clear()
	if is_instance_valid(hero):
		hero.queue_time = 0
	run_direction = 0
	last_run_tap = 0
	run_tap_released = true
	for key in ["left","right","up","down","attack","jump","special","dodge","shuriken"]:
		if InputMap.has_action(key):
			Input.action_release(key)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		clear_input()

func _input(event: InputEvent) -> void:
	if is_instance_valid(mobile_controls) and mobile_controls.handle_event(event):
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or event.keycode == KEY_NONE:
		return
	var missing_scan: bool = event.physical_keycode == KEY_NONE
	# On Windows an injected virtual key without a scan may arrive as Pause.
	var virtual_key: bool = OS.get_name() == "Windows" and event.physical_keycode == KEY_PAUSE and event.keycode != KEY_PAUSE
	if missing_scan or virtual_key:
		var normalized := event.duplicate() as InputEventKey
		normalized.physical_keycode = event.keycode
		get_viewport().set_input_as_handled()
		Input.parse_input_event.call_deferred(normalized)

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	if mode == "play" or not event.pressed:
		if event.is_action("left"):
			update_run(-1, event.pressed)
		elif event.is_action("right"):
			update_run(1, event.pressed)
	if event.pressed:
		if mode in ["title", "pause"] and view.handle_menu_key(event):
			get_viewport().set_input_as_handled()
			return
		if mode == "play":
			for action in ["jump","attack","special","dodge","shuriken"]:
				if event.is_action_pressed(action):
					actions.append(action)
					return
		match event.physical_keycode:
			KEY_F11: toggle_window()
			KEY_F10: toggle_rate()
			KEY_M: toggle_sound()
			KEY_ESCAPE, KEY_P:
				if mode in ["options","controls"]:
					close_submenu()
				elif mode == "play" or mode == "pause":
					pause()
				elif mode != "title":
					to_title()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if mode == "title" or mode in ["over","win"]:
					begin()
				elif mode == "play" and event.physical_keycode == KEY_SPACE:
					pause()
				elif mode == "pause":
					pause()
				elif mode == "clear":
					next_stage()
				elif mode == "controls":
					close_submenu()
			KEY_E:
				if mode == "play":
					actions.append("pickup")
			KEY_1:
				if mode == "title":
					set_style(0)
				elif mode == "sectors":
					begin_at(0)
				elif mode == "options":
					cycle_resolution()
			KEY_2:
				if mode == "title":
					set_style(1)
				elif mode == "sectors":
					begin_at(1)
				elif mode == "options":
					toggle_rate()
			KEY_5:
				if mode == "options":
					toggle_window()
			KEY_6:
				if mode == "options":
					toggle_sound()
			KEY_3:
				if mode == "sectors":
					begin_at(2)
				elif mode == "options":
					cycle_quality()
			KEY_4:
				if mode == "sectors":
					begin_at(3)
				elif mode == "options":
					cycle_volume()
			KEY_R:
				if mode in ["pause","over","win"]:
					begin()

func movement_axis() -> Vector2:
	var axis := Input.get_vector("left","right","up","down")
	if is_instance_valid(mobile_controls) and not mobile_controls.direction.is_zero_approx():
		return mobile_controls.direction
	return axis

func effective_run_direction() -> int:
	if is_instance_valid(mobile_controls) and not mobile_controls.direction.is_zero_approx():
		return mobile_controls.running
	return run_direction

func update_run(direction: int, pressed: bool) -> void:
	if not pressed:
		if Input.is_action_pressed("left" if direction < 0 else "right"):
			return
		if direction == run_direction:
			run_direction = 0
		if direction == last_run_tap:
			run_tap_released = true
		return
	if is_zero_approx(Input.get_axis("left", "right")):
		run_direction = 0
		last_run_tap = 0
		return
	if direction == last_run_tap and not run_tap_released:
		return
	var now := Time.get_ticks_msec()
	run_direction = direction if direction == last_run_tap and now - last_run_tap_ms <= T.RUN_TAP_MS else 0
	last_run_tap = direction
	last_run_tap_ms = now
	run_tap_released = false

func begin() -> void:
	begin_at(0)

func begin_at(index: int) -> void:
	fade = 1.0
	clear_input()
	stage = index
	score = 0
	bank = T.LIVES
	focus = 20
	stars = T.SHURIKEN_CAP
	elapsed = 0
	for key in stats:
		stats[key] = 0
	prepare_stage(stage)
	mode = "play"
	sound("menu")

func to_title() -> void:
	if mode != "title":
		save_record()
		prepare_stage(0)
		mode = "title"
		set_music("menu")

func pause() -> void:
	mode = "pause" if mode == "play" else "play"
	clear_input()
	air.stream_paused = mode == "pause"
	var speed := 0.0 if mode == "pause" else 1.0
	for fighter in actors.get_children():
		fighter.sprite.speed_scale = speed
	for emitter in $Efectos.get_children():
		emitter.speed_scale = speed
	sound("menu")

func toggle_window() -> void:
	fullscreen = not fullscreen
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	if not fullscreen and not qa_session:
		DisplayServer.window_set_size(WINDOW_SIZES[res_index])
	save_settings()
	sound("menu")

func toggle_rate() -> void:
	fps_limit = 60 if fps_limit == 120 else 120
	Engine.max_fps = fps_limit
	rate_banner = 1.8
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if fps_limit == 60 else DisplayServer.VSYNC_DISABLED)
	sync_physics_rate()
	save_settings()
	sound("menu")

func sync_physics_rate() -> void:
	# 60fps mode or auto-low on modest/web => 60Hz physics to cut CPU in half.
	if qa_session and OS.get_cmdline_user_args().has("--fixed-simulation"):
		return
	var want := 120
	if fps_limit == 60:
		want = 60
	elif effective_quality <= 0:
		want = 60
	elif OS.has_feature("web") and effective_quality <= 1:
		want = 60
	if Engine.physics_ticks_per_second != want:
		Engine.physics_ticks_per_second = want
		Engine.max_physics_steps_per_frame = 8

func open_sectors() -> void:
	if mode == "title":
		mode = "sectors"
		sound("menu")

func set_style(value: int) -> void:
	if mode == "title":
		hero_style = clampi(value,0,1)
		save_settings()
		sound("menu")

func open_submenu(submenu: String) -> void:
	if mode in ["title","pause"]:
		submenu_return = mode
		mode = submenu
		sound("menu")

func close_submenu() -> void:
	mode = submenu_return
	sound("menu")

func cycle_quality() -> void:
	quality = (quality + 1) % 4
	apply_quality()
	save_settings()
	sound("menu")

func quality_name() -> String:
	match quality:
		0: return "Bajo"
		1: return "Medio"
		2: return "Alto"
		_: return "Auto (%s)" % ["Bajo","Medio","Alto"][effective_quality]

func apply_quality() -> void:
	effective_quality = resolve_quality()
	ambient_motes.visible = effective_quality > 0 and world.visible
	if ambient_motes.visible:
		ambient_motes.amount = 10 if effective_quality == 1 else 18
	scenery.set_detail(effective_quality)
	if view and view.grade_rect and view.grade_rect.material is ShaderMaterial:
		var mat := view.grade_rect.material as ShaderMaterial
		mat.set_shader_parameter("grain_amount", 0.0 if effective_quality == 0 else (0.02 if effective_quality == 1 else 0.03))
		mat.set_shader_parameter("vignette_strength", 0.7 if effective_quality < 2 else 0.9)
	sync_physics_rate()

func frame_budget() -> float:
	return 1000.0 / (60.0 if fps_limit == 60 or OS.has_feature("web") else 120.0)

func resolve_quality() -> int:
	if quality >= 0 and quality <= 2:
		return quality
	# Auto: start conservative on web/mobile, higher on desktop.
	var base := 1 if (mobile_mode or OS.has_feature("web")) else 2
	# Drop if sustained slow frames (budget follows the selected 60/120 Hz target).
	var budget_ms := frame_budget()
	var target_ms := budget_ms * 1.18 + 1.1
	if perf_slow >= 1.0 or perf_accum_ms > target_ms * 1.25:
		base -= 1
	if perf_slow >= 2.5 or perf_accum_ms > target_ms * 1.8:
		base = 0
	# On web, prefer stable 60 over visual extras.
	if OS.has_feature("web") and perf_accum_ms > 18.0:
		base = mini(base, 1)
	# Raise slowly if stable.
	if base < 2 and not mobile_mode and perf_good > 5.0 and perf_slow < 0.2 and perf_accum_ms < target_ms * 0.85:
		base += 1
	return clampi(base, 0, 2)

func cycle_resolution() -> void:
	res_index = (res_index+1) % WINDOW_SIZES.size()
	if not fullscreen:
		DisplayServer.window_set_size(WINDOW_SIZES[res_index])
	save_settings()
	sound("menu")

func res_label() -> String:
	var size: Vector2i = WINDOW_SIZES[res_index]
	return "%d × %d" % [size.x, size.y]

func cycle_volume() -> void:
	mix_volume_db = mix_volume_db+3.0
	if mix_volume_db > 6.0:
		mix_volume_db = -12.0
	if mix_bus >= 0:
		AudioServer.set_bus_volume_db(mix_bus,mix_volume_db)
	save_settings()
	sound("menu")

func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_FILE) != OK:
		return
	var stored_fps = config.get_value("display", "fps", 120)
	fps_limit = stored_fps if stored_fps in [60, 120] else 120
	quality = clampi(config.get_value("display", "quality", 3), 0, 3)
	res_index = clampi(config.get_value("display", "resolution", 0), 0, WINDOW_SIZES.size() - 1)
	fullscreen = config.get_value("display", "fullscreen", fullscreen) == true
	mix_volume_db = clampf(config.get_value("preferences", "volume_db", 0.0), -12.0, 6.0)
	muted = config.get_value("preferences", "muted", false) == true
	hero_style = clampi(config.get_value("preferences", "style", 0), 0, 1)
	Engine.max_fps = fps_limit
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if fps_limit == 60 else DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	if not fullscreen:
		DisplayServer.window_set_size(WINDOW_SIZES[res_index])
	AudioServer.set_bus_volume_db(mix_bus, mix_volume_db)
	apply_quality()

func save_settings() -> void:
	if no_save:
		return
	var config := ConfigFile.new()
	config.set_value("display", "fps", fps_limit)
	config.set_value("display", "quality", quality)
	config.set_value("display", "resolution", res_index)
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("preferences", "volume_db", mix_volume_db)
	config.set_value("preferences", "muted", muted)
	config.set_value("preferences", "style", hero_style)
	config.save(SETTINGS_FILE)

func toggle_sound() -> void:
	muted = not muted
	AudioServer.set_bus_mute(0, muted or mute_lock)
	save_settings()
	sound("menu")

# One outstanding request. Keep the next sector resident until select() takes ownership.
var warm_paths: Array[String] = []
var warm_pending := ""
var warm_cache: Dictionary = {}
var warm_delay := 0.0

func plan_loads(index: int) -> void:
	warm_paths.clear()
	# Preserve warmed title resources when Jugar starts the same sector.
	for key in ["guard","ranger","heavy",["bronce","sombra","ranger","regent"][index]]:
		warm_paths.append(Fighter.ATLAS_PATHS[key])
	warm_paths.append("res://assets/audio/boss%d.ogg" % index)
	if index+1 < NAMES.size():
		for i in 2:
			warm_paths.append(View.SECTOR_ART_PATHS[index+1][i])
		warm_paths.append("res://assets/audio/air_%d.ogg" % (index+1))
		warm_paths.append("res://assets/audio/stage%d.ogg" % (index+1))
	else:
		warm_paths.append("res://assets/audio/win.ogg")
	for path in warm_cache.keys():
		if not warm_paths.has(path):
			warm_cache.erase(path)
	warm_delay = 0.06

func warm_assets(dt: float) -> void:
	if not warm_pending.is_empty():
		var status := ResourceLoader.load_threaded_get_status(warm_pending)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			warm_cache[warm_pending] = ResourceLoader.load_threaded_get(warm_pending)
		warm_pending = ""
	if warm_paths.is_empty() or mode == "pause":
		return
	warm_delay -= dt
	if warm_delay > 0.0:
		return
	# Single-threaded web build. Use title or breaks between waves for decoding.
	if OS.has_feature("web") and mode == "play" and active:
		return
	var path: String = warm_paths.pop_front()
	if ResourceLoader.has_cached(path):
		return
	warm_delay = 0.09
	if OS.has_feature("web"):
		warm_cache[path] = load(path)
	elif ResourceLoader.load_threaded_request(path) == OK:
		warm_pending = path

func prepare_stage(index: int) -> void:
	stage = index
	air.stream_paused = false
	camera_lift = 0
	kick = Vector2.ZERO
	select_air(index)
	set_music("stage"+str(stage))
	camera_x = 0
	previous_camera = 0
	scenery.select(index,View.sector_art(index),stage_width(),effective_quality)
	scenery.scroll(render_origin)
	if DisplayServer.get_name() != "headless":
		plan_loads(index)
	ambient_motes.color = scenery.dust_color()
	if index == 0:
		ambient_motes.gravity = Vector2(6,-5); ambient_motes.direction = Vector2(0.35,-1); ambient_motes.scale_amount_max = 1.8
	elif index == 1:
		ambient_motes.gravity = Vector2(-18,18); ambient_motes.direction = Vector2(-1,1); ambient_motes.scale_amount_max = 3.4
	elif index == 2:
		ambient_motes.gravity = Vector2(18,42); ambient_motes.direction = Vector2(-0.2,1); ambient_motes.scale_amount_max = 2.4
	else:
		ambient_motes.gravity = Vector2(4,-10); ambient_motes.direction = Vector2(0.1,-1); ambient_motes.scale_amount_max = 2.6
	sector_time = 0.0
	stage_intro = 0.9
	wave = 0
	active = false
	warmup = 0
	banner = 2.25
	hazard_clock = 2.1
	freeze = 0
	shake = 0
	pending.clear()
	loot.clear()
	dangers.clear()
	visuals.clear()
	projectiles.clear()
	trap_memory.clear()
	route_clock = 0.0
	string_hits = 0
	string_time = 0.0
	load_props()
	for node in emitters:
		node.queue_free()
	emitters.clear()
	for node in actors.get_children():
		actors.remove_child(node)
		node.queue_free()
	enemies.clear()
	hero = Fighter.new()
	hero.world = self
	hero.position = Vector2(90,240)
	actors.add_child(hero)
	loot.append({"p":Routes.SECRETS[stage],"clock":0.0,"kind":"relic"})
	if stage == 0:
		loot.append({"p":Routes.SALT_RELIC,"clock":0.0,"kind":"relic"})
	modulate = Color.WHITE

func _process(dt: float) -> void:
	warm_assets(dt)
	rate_banner = maxf(0,rate_banner-dt)
	auto_notice = maxf(0.0, auto_notice - dt)
	fade = maxf(0.0,fade-dt*1.6)
	stage_intro = maxf(0.0,stage_intro-dt)
	# Auto quality: sample real frame time, adapt slowly.
	if quality == 3 and dt > 0.0:
		perf_timer += dt
		perf_samples += 1
		perf_accum_ms = lerpf(perf_accum_ms, dt * 1000.0, 0.08)
		var target_ms := frame_budget()*1.15
		if dt * 1000.0 > target_ms:
			perf_slow = minf(perf_slow + dt, 6.0)
			perf_good = 0.0
		else:
			perf_good = minf(perf_good + dt, 8.0)
			perf_slow = maxf(0.0, perf_slow - dt * 0.5)
		if perf_timer >= 1.5:
			var before := effective_quality
			effective_quality = resolve_quality()
			if effective_quality != before:
				apply_quality()
				auto_notice = 2.0
			perf_timer = 0.0
	var paused := mode == "pause" or (mode in ["options","controls"] and submenu_return == "pause")
	mix_music(dt,paused)
	if not paused:
		combat_clock += dt
	var in_world := mode in ["play","clear","win","over","pause"]
	var changed := mode != last_mode
	if changed:
		world.visible = in_world
		actors.visible = in_world
		$Efectos.visible = in_world
		ambient_motes.visible = in_world and effective_quality > 0
		last_mode = mode
	var tick := Engine.get_physics_frames()
	var refresh := changed or tick != last_tick
	last_tick = tick
	var need_redraw := refresh or mode != "play"
	if need_redraw and mode != "play" and not changed:
		# Throttle static/menu redraws to save CPU/GPU, especially on web.
		_redraw_accum = _redraw_accum + dt
		if _redraw_accum < (0.05 if mode == "pause" else 0.033):
			need_redraw = false
		else:
			_redraw_accum = 0.0
	else:
		_redraw_accum = 0.0
	if need_redraw:
		view.queue_redraw()
	if not in_world:
		return
	# Match Godot's interpolated actors, including between fixed simulation ticks.
	var scroll := lerpf(previous_camera,camera_x,Engine.get_physics_interpolation_fraction())
	if absf(camera_x-previous_camera) > 32.0 or mode != "play":
		scroll = camera_x
	var impact := Vector2.ZERO
	if mode == "play" and (shake > 0 or kick.length_squared() > 0.001):
		# One directional kick, then a damped return. Avoid buzzing during hitstop.
		var weight := 0.22 if freeze > 0.0 else 0.68
		impact.x = sin(combat_clock*54.0)*shake*weight + kick.x
		impact.y = cos(combat_clock*41.0)*shake*weight*0.42 + kick.y
	# Modern framing: the camera eases up with jumps and raised platforms.
	var lift_goal := clampf(hero.altitude*0.20 + maxf(0.0,hero.elevation-24.0)*0.10, 0.0, 18.0)
	camera_lift = lerpf(camera_lift, lift_goal, 1.0 - exp(-7.0*dt))
	var origin := Vector2(scroll,-camera_lift)-impact
	var origin_changed := render_origin != origin
	if origin_changed:
		if not refresh:
			view.queue_redraw()
			panorama.queue_redraw()
		$Camara.position = origin + Vector2(320,180)
		$Camara.force_update_scroll()
		render_origin = origin
		scenery.scroll(origin)
		ambient_motes.position = Vector2(scroll+320,205)
	if refresh and (changed or (mode == "play" and (origin_changed or tick % 2 == 0))):
		panorama.queue_redraw()

func _physics_process(dt: float) -> void:
	effect_budget = 0
	sound_budget = 0
	previous_camera = camera_x
	if mode == "clear":
		terminal_clock += dt
		if terminal_clock > 5.5:
			next_stage()
		return
	if mode != "play":
		return
	kick *= exp(-dt*17.0)
	if freeze > 0:
		freeze = maxf(0,freeze-dt)
		return
	elapsed += dt
	sector_time += dt
	route_clock += dt
	string_time = maxf(0,string_time-dt)
	if string_time == 0:
		string_hits = 0
	banner = maxf(0,banner-dt)
	shake = move_toward(shake,0,28*dt)
	if hero.health > 0:
		for action in actions:
			if action == "pickup":
				collect_nearby(true)
			else:
				if action == "jump" and hero.altitude == 0 and hero.state in ["idle","walk"]:
					stats.jumps += 1
				hero.hero_action(action)
	actions.clear()
	hero.sim(dt)
	if hero.elevation > 8.0:
		stats.raised_frames += 1
	# defeated() removes the current enemy. Keep the order without copying the array.
	var index := 0
	while index < enemies.size():
		var enemy = enemies[index]
		enemy.sim(dt)
		if index < enemies.size() and enemies[index] == enemy:
			index += 1
	step_world(dt)
	if hero.health <= 0:
		if hero.clock > 1.0:
			lose_life()
		return
	var maximum := stage_width()-640
	var gates: Array = Routes.GATES[stage]
	var desired := clampf(hero.position.x-T.CAMERA_CHASE,0,maximum)
	desired = clampf(desired+clampf(hero.velocity.x*0.10,-16.0,16.0),0,maximum)
	if active:
		desired = maxf(camera_x,clampf(gates[wave]-T.CAMERA_CHASE,0,maximum))
	camera_x = lerpf(camera_x, maxf(camera_x,desired), 1-exp(-T.CAMERA_SMOOTH*dt))
	if wave < gates.size() and not active and hero.position.x >= gates[wave]:
		start_wave()
	if not active and wave >= gates.size() and hero.position.x >= stage_width()-62:
		stage_clear()

func constrain(point: Vector2, role: String, entering: bool) -> Vector2:
	var low := camera_x + (16 if role == "hero" else 10)
	var high := camera_x + (620 if role == "hero" else 628)
	if entering:
		low -= 68
		high += 68
	if role == "hero" and not active:
		high = minf(stage_width()-15, high)
	var x := clampf(point.x,low,high)
	return Vector2(x,clampf(point.y,T.FLOOR_TOP,floor_limit(x)))

func floor_limit(x: float) -> float:
	if stage == 2:
		return 294.0 - 12.0*smoothstep(860.0,1100.0,x)*(1.0-smoothstep(1410.0,1580.0,x))
	return T.FLOOR_BOTTOM

func stage_width() -> float:
	return Routes.WIDTHS[stage]

func height_at(point: Vector2) -> float:
	return Routes.height_at(stage,point,route_clock)

func carry_platform(point: Vector2, dt: float) -> float:
	for spec in Routes.PLATFORMS[stage]:
		if not spec[5]:
			continue
		var previous := Routes.deck(spec,route_clock-dt)
		if previous.has_point(point):
			return Routes.deck(spec,route_clock).position.y-previous.position.y
	return 0.0

func load_props() -> void:
	for body in $Escenario.get_children():
		$Escenario.remove_child(body)
		body.queue_free()
	props.clear()
	for spec in Routes.PROPS[stage]:
		var rect := Rect2(spec[0],spec[1],spec[2],spec[3])
		var barrier := StaticBody2D.new()
		barrier.position = rect.get_center()
		barrier.collision_layer = 4 if spec[4] else 2
		barrier.collision_mask = 0
		var hit := CollisionShape2D.new()
		var volume := RectangleShape2D.new()
		volume.size = rect.size
		hit.shape = volume
		barrier.add_child(hit)
		$Escenario.add_child(barrier)
		props.append({"rect":rect,"tall":spec[4],"body":barrier,"damage":0})

func start_wave() -> void:
	active = true
	wave_score = score
	warmup = 0.15 if wave == 0 else 0.21
	pending = WAVES[stage][wave].duplicate()
	if wave == 3:
		banner = 1.5

func spawn(role: String, index: int) -> void:
	var enemy = Fighter.new()
	enemy.role = role
	var opening_guard := stage == 0 and wave == 0 and role == "guard"
	if opening_guard:
		enemy.approach_speed = T.OPENING_GUARD_SPEED
	enemy.skin = {"guard":1,"runner":2,"ranger":3,"heavy":4,"duelist":5,"boss":6+stage}[role]
	enemy.world = self
	enemy.max_health = {"guard":3,"runner":3,"ranger":3,"heavy":5,"duelist":4,"boss":16+stage*4}[role]
	enemy.health = enemy.max_health
	enemy.retreat = 1.0 if index % 2 == 0 else -1.0
	var left := index%3 == 1 and role != "boss"
	enemy.facing = 1.0 if left else -1.0
	enemy.entry = 0.33 if role == "boss" else 0.56
	enemy.recovery = 0.62 if role == "boss" else 0.75 + index*0.19
	var entrance := 596.0 if wave == 0 and index == 0 else 658.0
	enemy.position = Vector2(camera_x + (-18 if left else entrance), 183 + (index*37+wave*15)%103)
	if opening_guard:
		enemy.position = Vector2(camera_x + (-18 if left else 420), 252 if left else 219)
	if stage == 0 and wave == 1 and role == "runner":
		# Enter through the ground lane in front of the raised cargo deck.
		enemy.position = Routes.SALT_RUNNER_ENTRANCE
		enemy.facing = 1.0 if hero.position.x > enemy.position.x else -1.0
	if role == "boss":
		set_music("boss"+str(stage))
		sound("boss")
		enemy.position.x = clampf(hero.position.x+hero.facing*132,camera_x+80,camera_x+565)
		enemy.facing = -hero.facing
	if role in ["runner","boss"]:
		enemy.altitude = 80 if role == "boss" else 46
		enemy.lift = -24
	actors.add_child(enemy)
	particles(enemy.position-Vector2(0,10),Color("#ffe4a6") if role == "boss" else Color("#cbb28e"),10 if role == "boss" else 6)
	if role == "boss":
		visuals.append({"p":enemy.position-Vector2(0,18),"life":0.6,"max":0.6,"type":"ring"})
	enemy.set_state("enter")
	enemies.append(enemy)

func step_world(dt: float) -> void:
	if active:
		warmup -= dt
		if not pending.is_empty() and warmup <= 0 and (pending[0] != "boss" or enemies.size() <= (1 if stage >= 2 else 0)):
			var index: int = WAVES[stage][wave].size()-pending.size()
			spawn(pending.pop_front(),index)
			warmup = T.WAVE_GAP if pending.size() == 1 and wave == 3 else 0.30
		if pending.is_empty() and enemies.is_empty():
			active = false
			wave += 1
			score += 150
			sound("clear")
			if wave <= 3:
				loot.append({"p":hero.position+Vector2(62,-16),"clock":0.0,"kind":"heal" if wave != 2 else "stars"})
	step_traps(dt)
	for i in range(visuals.size()-1,-1,-1):
		visuals[i].life -= dt
		if visuals[i].life <= 0:
			visuals.remove_at(i)
	if visuals.size() > 48:
		visuals = visuals.slice(visuals.size()-48, visuals.size())
	for pack in loot:
		pack.clock += dt
		pack.p = Vector2(clampf(pack.p.x,20,stage_width()-25),clampf(pack.p.y,T.FLOOR_TOP,floor_limit(pack.p.x)))
	collect_nearby(false)
	for i in range(projectiles.size()-1,-1,-1):
		var shot: Dictionary = projectiles[i]
		var previous: Vector2 = shot.p
		shot.p += shot.v * dt
		shot.age += dt
		if shot.age > 5 or shot.p.x < camera_x-35 or shot.p.x > camera_x+680:
			projectiles.remove_at(i)
		elif shot.get("friendly",false):
			if test_star(previous,shot):
				projectiles.remove_at(i)
		elif blocked_shot(previous, shot):
			particles(shot.p-Vector2(0,14+shot.get("height",0.0)),Color("#c8b28a"),5)
			projectiles.remove_at(i)
		elif absf(hero.elevation+hero.altitude-shot.get("height",0.0)) < 18 and absf(hero.position.y-shot.p.y) < 10:
			var crossing := clampf(hero.position.x,minf(previous.x,shot.p.x),maxf(previous.x,shot.p.x))
			if absf(hero.position.x-crossing) < 11 and hurt_hero(1,shot.v.normalized()*75):
				particles(shot.p-Vector2(0,14),Color("#ffd591"),7)
				projectiles.remove_at(i)
	for i in range(dangers.size()-1,-1,-1):
		var danger: Dictionary = dangers[i]
		danger.left -= dt
		if danger.left <= 0:
			var offset: Vector2 = hero.position-danger.p
			var style: String = danger.kind
			particles(danger.p, Color("#d2eee2") if stage == 2 else Color("#ff9c6e"),16)
			visuals.append({"p":danger.p,"life":0.45,"max":0.45,"type":style})
			sound("trap")
			if hero.altitude+hero.elevation < 25 and Vector2(offset.x,offset.y*1.45).length() < danger.radius:
				hurt_hero(1 if style == "dart" else 2,offset.normalized()*82)
			dangers.remove_at(i)

func pickup_hint(pack: Dictionary) -> String:
	var delta: Vector2 = hero.position - pack.p
	if hero.health <= 0 or hero.altitude >= 11 or absf(delta.x) >= 38 or absf(delta.y) >= 25:
		return ""
	var problem := pickup_problem(pack)
	return "RECOGER" if problem.is_empty() else problem

func pickup_problem(pack: Dictionary) -> String:
	match pack.get("kind", "heal"):
		"heal":
			if hero.health >= hero.max_health:
				return "VIDA LLENA"
		"stars":
			if stars >= T.SHURIKEN_CAP:
				return "SHURIKEN AL MÁXIMO"
		"relic":
			if hero.elevation <= 10:
				return "SUBÍ POR LA RAMPA"
	if absf(hero.elevation - height_at(pack.p)) >= 14:
		return "ACERCATE POR EL MISMO NIVEL"
	return ""

func collect_nearby(manual: bool) -> void:
	if hero.health <= 0 or hero.altitude >= 11:
		return
	var reach := Vector2(38, 25) if manual else Vector2(24, 18)
	var nearest := -1
	var nearest_distance := INF
	for i in range(loot.size()):
		var pack: Dictionary = loot[i]
		var delta: Vector2 = hero.position - pack.p
		if absf(delta.x) >= reach.x or absf(delta.y) >= reach.y or not pickup_problem(pack).is_empty():
			continue
		var distance := delta.length_squared()
		if distance < nearest_distance:
			nearest = i
			nearest_distance = distance
	if nearest < 0:
		return
	var pack: Dictionary = loot[nearest]
	loot.remove_at(nearest)
	var kind: String = pack.get("kind", "heal")
	var label := "RELIQUIA"
	if kind == "heal":
		var restored: int = mini(hero.max_health - hero.health, T.HEAL_AMOUNT)
		hero.health += restored
		label = "+%d" % restored
	elif kind == "relic":
		focus = minf(100, focus + 45)
		stats.secrets += 1
		score += 450
	else:
		var gained := mini(T.SHURIKEN_CAP - stars, 3)
		stars += gained
		focus = minf(100, focus + 3)
		label = "+%d" % gained
	var visual_pos: Vector2 = pack.p - Vector2(0, 22 + height_at(pack.p))
	particles(visual_pos, Color("#a1e5cc"), 14)
	visuals.append({"p":visual_pos,"life":0.72,"max":0.72,"type":"heal","label":label})
	if kind == "relic":
		visuals.append({"p":visual_pos,"life":0.5,"max":0.5,"type":"ring"})
	score += 100
	stats.loot += 1
	sound("pickup")

func can_attack(enemy) -> bool:
	if enemy.role == "boss":
		return true
	var count := 0
	var shot_count := 0
	for other in enemies:
		if other != enemy and other.state in ["tell","strike"]:
			count += 1
			# Stagger a second tell so two melee hits never share the same cue.
			if other.state == "tell" and other.clock < 0.13 and other.chosen_action != "shot" and enemy.role != "ranger":
				return false
			if other.chosen_action == "shot":
				shot_count += 1
	return count < T.ACTORS_PER_ATTACK and (enemy.role != "ranger" or shot_count == 0)

func separation(enemy) -> Vector2:
	if enemies.size() <= 1:
		return Vector2.ZERO
	var force := Vector2.ZERO
	for other in enemies:
		if other == enemy or other.state in ["down","enter"]:
			continue
		var delta: Vector2 = enemy.position-other.position
		var ax := absf(delta.x)
		var ay := absf(delta.y)
		if ax < 27.0 and ay < 20.0:
			var side := signf(delta.y) if ay > 1.0 else float(enemy.retreat)
			force.y += side * (52.0-ay*1.9)
			force.x += signf(delta.x)*8.0
	return force.limit_length(51.0)

func strike(attacker, reach: float, lane: float, damage: int, force: float, kind: String) -> int:
	if attacker.role != "hero" and hero.health <= 0:
		return 0
	var circular := kind in ["special","enemy_sweep"]
	var friendly: bool = attacker == hero
	var hits := 0
	# Only four opponents at most. Test the current transforms, not the previous
	# physics-server snapshot, and keep draw order independent of damage.
	for i in range(enemies.size() if friendly else 1):
		var target = enemies[i] if friendly else hero
		if target.health <= 0 or target.entry > 0 or attacker.unique_hits.has(target.get_instance_id()):
			continue
		var delta: Vector2 = target.position-attacker.position
		if absf(delta.y) > lane or (not circular and delta.x*attacker.facing < -7):
			continue
		if circular and Vector2(delta.x/reach,delta.y/lane).length_squared() > 1.0:
			continue
		if not circular and delta.x*attacker.facing > reach+target.half_width():
			continue
		if not attacking_height(attacker,target,kind):
			continue
		# A block, parry or dodge consumes this swing too.
		attacker.unique_hits[target.get_instance_id()] = true
		var side := signf(delta.x) if absf(delta.x)>1 else float(attacker.facing)
		var direction := Vector2(side * force, signf(delta.y)*force*0.12)
		var landed: bool
		if attacker.role == "hero":
			landed = target.receive(damage,direction,true)
			if landed:
				record_hit(target,kind,damage)
		else:
			landed = hurt_hero(damage,direction)
		if landed:
			hits += 1
	if attacker.role == "hero":
		cut_prop(attacker,reach,lane,damage)
	return hits

func attacking_height(attacker,target,kind: String) -> bool:
	var difference: float = absf(attacker.altitude+attacker.elevation-target.altitude-target.elevation)
	if kind == "dive":
		return difference < 35
	return difference < 23

func cut_prop(attacker, reach: float, lane: float, damage: int) -> void:
	for prop in props:
		if prop.damage >= 2 or prop.tall:
			continue
		if attacker.altitude + attacker.elevation > 26.0:
			continue
		var center: Vector2 = prop.rect.get_center()
		var d: Vector2 = center-attacker.position
		var id: int = prop.body.get_instance_id()
		if attacker.unique_hits.has(id):
			continue
		if absf(d.y) <= lane+11 and absf(d.x) <= reach+14 and d.x*attacker.facing > -7:
			attacker.unique_hits[id] = true
			prop.damage += damage
			sound("clang")
			particles(center-Vector2(0,20),Color("#ddab77"),8 if prop.damage == 1 else 20)
			if prop.damage >= 2:
				prop.body.collision_layer = 0
				score += 40
				stats.props += 1
				var kind := "stars"
				if hero.health <= 4 and rng.randf() < 0.35:
					kind = "heal"
				loot.append({"p":center,"clock":0.0,"kind":kind})

func steer(from: Vector2, desired: Vector2) -> Vector2:
	var heading := Vector2(signf(desired.x),0)
	for prop in props:
		if prop.damage >= 2:
			continue
		var box: Rect2 = prop.rect.grow(12)
		if box.has_point(from+heading*29) and absf(desired.x)>8:
			var upper := box.position.y-3
			var lower := box.end.y+3
			var aim := upper if upper >= T.FLOOR_TOP and (lower > floor_limit(from.x) or from.y < box.get_center().y) else lower
			if absf(from.y-aim) > 2:
				return Vector2(heading.x*0.35,signf(aim-from.y))
	return desired

# Horizontal steering alone cannot resolve a crate between two depth lanes.
# Clear the nearest side, then commit to crossing before pursuing in X again.
func lane_detour(from: Vector2, destination: Vector2, half: float) -> Vector2:
	if absf(destination.y-from.y) < 26:
		return Vector2.ZERO
	for prop in props:
		if prop.damage >= 2:
			continue
		var box: Rect2 = prop.rect
		var dy := signf(destination.y-from.y)
		if (destination.y-box.get_center().y)*dy < box.size.y*0.5:
			continue
		var distance := (box.get_center().y-from.y)*dy
		if distance < -box.size.y*0.5-6 or distance > box.size.y*0.5+17:
			continue
		var left := box.position.x-half-4
		var right := box.end.x+half+4
		if from.x < left-9 or from.x > right+9:
			continue
		if from.x <= left or from.x >= right:
			return Vector2(0,dy)
		var escape_left := from.x < box.get_center().x
		if left < camera_x+11:
			escape_left = false
		elif right > camera_x+626:
			escape_left = true
		return Vector2(-1 if escape_left else 1,0)
	return Vector2.ZERO

func steer_guard(from: Vector2, desired: Vector2, destination: Vector2) -> Vector2:
	var heading := signf(destination.x - from.x)
	if heading == 0.0:
		return desired
	for prop in props:
		if prop.damage >= 2:
			continue
		var box: Rect2 = prop.rect.grow_individual(8.0, 9.0, 8.0, 9.0)
		var near_edge := box.position.x if heading > 0.0 else box.end.x
		var far_edge := box.end.x if heading > 0.0 else box.position.x
		if (near_edge - from.x) * heading > 30.0 or (far_edge - from.x) * heading <= 0.0 or (destination.x - near_edge) * heading < 0.0:
			continue
		var upper := box.position.y - 3.0
		var lower := box.end.y + 3.0
		if maxf(from.y, destination.y) <= upper or minf(from.y, destination.y) >= lower:
			continue
		var aim := upper if upper >= T.FLOOR_TOP and (lower > floor_limit(from.x) or from.y < box.get_center().y) else lower
		var speed := maxf(35.0, desired.length())
		var lane_speed := clampf((aim - from.y) * 12.0, -speed, speed)
		var forward_speed := speed * (0.28 if absf(aim - from.y) > 5.0 else 1.0)
		return Vector2(heading * forward_speed, lane_speed).limit_length(speed)
	return desired

func step_traps(dt: float) -> void:
	for k in trap_memory:
		trap_memory[k] = maxf(0,trap_memory[k]-dt)
	for i in range(Routes.TRAPS[stage].size()):
		var spec: Array = Routes.TRAPS[stage][i]
		var point := Vector2(spec[0],spec[1])
		if hero.health > 0 and hero.position.distance_to(point) < 86 and trap_memory.get(i,0.0) <= 0:
			trap_memory[i] = 6.3
			add_danger(point,false,spec[2])

func throw_star(who) -> void:
	if stars <= 0:
		return
	stars -= 1
	stats.stars_thrown += 1
	projectiles.append({"p":who.position+Vector2(who.facing*22,0),"v":Vector2(who.facing*286,0),
		"age":0.0,"friendly":true,"height":who.altitude+who.elevation})
	sound("shuriken")

func crosses_box(a: Vector2, b: Vector2, box: Rect2) -> bool:
	if box.has_point(a) or box.has_point(b):
		return true
	var d := b-a
	var first := 0.0
	var last := 1.0
	for axis in 2:
		if is_zero_approx(d[axis]):
			if a[axis] < box.position[axis] or a[axis] >= box.end[axis]:
				return false
		else:
			var enter := (box.position[axis]-a[axis])/d[axis]
			var leave := (box.end[axis]-a[axis])/d[axis]
			first = maxf(first,minf(enter,leave))
			last = minf(last,maxf(enter,leave))
	return first <= last

func blocked_shot(previous: Vector2, shot: Dictionary) -> bool:
	for prop in props:
		if prop.damage >= 2 or (not prop.tall and shot.get("height",0.0) > 26.0):
			continue
		var wall: Rect2 = prop.rect
		if crosses_box(previous,shot.p,wall):
			return true
	return false

func test_star(previous: Vector2, shot: Dictionary) -> bool:
	for prop in props:
		if prop.damage >= 2 or (not prop.tall and shot.height > 26):
			continue
		var wall: Rect2 = prop.rect
		if crosses_box(previous,shot.p,wall):
			particles(shot.p-Vector2(0,25+shot.height),Color("#e8bf8e"),6)
			sound("clang")
			return true
	for foe in enemies:
		if foe.health <= 0 or foe.entry > 0:
			continue
		var line_y: float = shot.p.y
		if absf(line_y-foe.position.y) > 13 or absf(shot.height-foe.altitude-foe.elevation)>25:
			continue
		var near_x := clampf(foe.position.x,minf(previous.x,shot.p.x),maxf(previous.x,shot.p.x))
		if absf(foe.position.x-near_x) > 12:
			continue
		if foe.receive(1,Vector2(signf(shot.v.x)*49,0),true):
			record_hit(foe,"shuriken")
		else:
			sound("clang")
		return true
	return false

func record_hit(target, kind: String, damage := 1) -> void:
	stats.hits += 1
	string_time = T.COMBO_WINDOW
	string_hits += 1
	stats["combo"] = maxi(int(stats.get("combo", 0)), string_hits)
	focus = minf(100,focus+(10 if kind == "finisher" else (2 if kind == "special" else 6)))
	if kind != "combo" and stats.has(kind):
		stats[kind] += 1
	score += 25 + mini(string_hits, 20)
	var heavy: bool = kind in ["finisher","special","dive"] or target.health <= 0
	var pause_time := 0.066 if heavy else (0.025 if kind == "shuriken" else T.HIT_PAUSE)
	if heavy and role_is_hero_attack(kind):
		pause_time += minf(0.012, float(string_hits) * 0.0007)
	freeze = maxf(freeze,pause_time*(0.85 if target.role == "boss" else 1.0))
	shake = maxf(shake,2.6 if heavy else (0.52 if kind == "shuriken" else 1.05))
	if heavy:
		var kdir := signf(target.push.x)
		if kdir == 0.0:
			kdir = float(hero.facing)
		kick = Vector2(-kdir*3.2, -1.3) * (1.35 if kind in ["finisher","special"] else 1.0)
	if heavy:
		duck = 2.8
	play_impact(kind, target.health <= 0)
	var point: Vector2 = target.position-Vector2(0,30+target.altitude+target.elevation)
	particles(point,Color("#99dfcd") if kind == "special" else Color("#ffd685"),16 if kind in ["finisher","special"] else T.FX_COUNT)
	visuals.append({"p":point,"life":0.15,"max":0.15,"type":"spark","heavy":heavy,
		"face":signf(target.push.x),"magic":kind == "special"})
	if damage > 1:
		visuals.append({"p":point-Vector2(0,17),"life":0.48,"max":0.48,"type":"damage","label":str(damage)})
	# Combo milestone feedback (readable, non-spammy).
	if string_hits in [5, 10, 15, 20] and role_is_hero_attack(kind):
		visuals.append({"p":hero.position-Vector2(0,72+hero.elevation),"life":0.55,"max":0.55,"type":"heal","label":"COMBO x%d" % string_hits})
		sound("streak")

func role_is_hero_attack(kind: String) -> bool:
	return kind in ["combo","finisher","special","dive","shuriken"]

func hurt_hero(damage: int, direction: Vector2) -> bool:
	if not hero.receive(damage,direction,false):
		if hero.state == "dodge" and hero.evade_credit:
			hero.evade_credit = false
			stats.evaded += 1
			sound("evade")
			focus = minf(100,focus+14)
			visuals.append({"p":hero.position-Vector2(0,60+hero.elevation),"life":0.65,"max":0.65,"type":"heal","label":"EVASIÓN"})
		return false
	stats.incoming += 1
	string_hits = 0
	sound("hurt")
	particles(hero.position-Vector2(0,19),Color("#ff805e"),9)
	freeze = maxf(freeze,0.042)
	shake = 2.1
	return true

func defeated(enemy) -> void:
	if not enemies.has(enemy):
		return
	enemies.erase(enemy)
	stats.kills += 1
	score += 1200 if enemy.role == "boss" else (240 if enemy.role == "heavy" else 120)
	if enemy.role == "boss":
		particles(enemy.position-Vector2(0,19),Color("#ffe4a6"),26)
	elif enemy.role == "heavy":
		particles(enemy.position-Vector2(0,19),Color("#f0b27a"),16)
		visuals.append({"p":enemy.position-Vector2(0,15),"life":0.32,"max":0.32,"type":"blast"})
	else:
		particles(enemy.position-Vector2(0,19),Color("#e8c9a0"),10)
		visuals.append({"p":enemy.position-Vector2(0,15),"life":0.26,"max":0.26,"type":"spark"})
		visuals.append({"p":enemy.position-Vector2(0,18),"life":0.6,"max":0.6,"type":"steam"})
		visuals.append({"p":enemy.position-Vector2(0,15),"life":0.42,"max":0.42,"type":"blast"})
		shake = 2.8

func fire(enemy) -> void:
	var direction: Vector2 = Vector2(enemy.facing,0)
	var lanes := [-37.0,0.0,37.0] if enemy.role == "boss" else [0.0]
	for dy in lanes:
		var aim: float = hero.position.y-enemy.position.y
		var speed: float = T.FIRE_SPEED
		var drift: float = dy
		if enemy.role == "boss":
			speed = 158.0
			drift = dy+clampf(aim,-24.0,24.0)*0.62
		projectiles.append({"p":enemy.position+direction*17,"v":direction*speed+Vector2(0,drift),"age":0.0,"height":enemy.elevation,"kind":"boss" if enemy.role == "boss" else "dart"})
	stats.shots += 1
	sound("shot")

func boss_warning(enemy) -> void:
	add_danger(hero.position,true,"fire")
	add_danger(hero.position+Vector2(enemy.facing*48,-24),true,"fire")

func rain_blades(enemy) -> void:
	var count: int = 4
	var step: float = 49.0
	var stagger: float = 0.18
	var radius_bonus: int = 0
	if enemy.eclipse_phase:
		count = 8
		step = 38.0
		stagger = 0.12
		radius_bonus = 2
	elif enemy.reinforced:
		count = 6
		step = 42.0
		stagger = 0.15
		radius_bonus = 1
	var base_x: float = hero.position.x - float(count - 1) * step * 0.5
	for i in range(count):
		var p: Vector2 = Vector2(base_x + float(i) * step, hero.position.y + float((-1 if i % 2 else 1) * 24))
		p = Vector2(clampf(p.x, camera_x + 30.0, camera_x + 610.0), clampf(p.y, T.FLOOR_TOP + 8.0, floor_limit(p.x) - 8.0))
		add_danger(p, false, "spark")
		dangers[-1].left += float(i) * stagger
		dangers[-1].duration = dangers[-1].left
		dangers[-1].radius += radius_bonus
		var rain_color := Color("#d7f1ff") if not enemy.eclipse_phase else Color("#d9c8ff")
		var rain_alpha := 0.72 if not enemy.eclipse_phase else 0.48
		visuals.append({"p": p + Vector2(0.0, -120.0 - float(i) * 8.0), "life": 0.42 + float(i) * stagger, "max": 0.42 + float(i) * stagger, "type": "rain", "target": p, "color": rain_color, "alpha": rain_alpha})
		var rain_particles := 3 if not enemy.eclipse_phase else 2
		particles(p + Vector2(0.0, -90.0 - float(i) * 6.0), Color("#c9e8ff") if not enemy.eclipse_phase else Color("#d8cbff"), rain_particles)

func echo_cue(enemy) -> void:
	var p: Vector2 = constrain(hero.position-Vector2(hero.facing*66,-16),"boss",false)
	enemy.echo_target = p
	visuals.append({"p":p,"life":0.56,"max":0.56,"type":"echo","color":Color("#8fe3a8")})
	particles(p-Vector2(0,10),Color("#8fd8a8"),10)
	sound("warning")

func shadow_step(enemy) -> void:
	var old: Vector2 = enemy.position
	particles(old-Vector2(0,24),Color("#6fa77a"),20)
	visuals.append({"p":old-Vector2(0,18),"life":0.28,"max":0.28,"type":"steam"})
	enemy.position = constrain(enemy.echo_target,"boss",false)
	enemy.reset_physics_interpolation()
	enemy.facing = hero.facing
	particles(enemy.position-Vector2(0,24),Color("#c7f0b0"),18)
	visuals.append({"p":enemy.position-Vector2(0,30),"life":0.34,"max":0.34,"type":"echo","color":Color("#b7f0a8")})
	add_danger(enemy.position+Vector2(enemy.facing*40,0),false,"thorn")

func add_danger(point: Vector2, big: bool, kind: String = "fire") -> void:
	var x := clampf(point.x,camera_x+25,camera_x+614)
	var location := Vector2(x,clampf(point.y,T.FLOOR_TOP+4,floor_limit(x)-4))
	var until := T.HAZARD_TIME + (0.16 if kind == "spark" else (-0.12 if kind == "dart" else 0.0))
	dangers.append({"p":location,"left":until,"duration":until,"radius":T.HAZARD_RADIUS+(8 if big else (-4 if kind == "dart" else 0)),"kind":"lightning" if kind == "spark" else kind})
	stats.hazards += 1
	sound("warning")

func dodge_trace(who) -> void:
	var p: Vector2 = who.position-Vector2(0,13+who.elevation)
	visuals.append({"p":p,"life":0.16,"max":0.16,"type":"dodge","face":who.facing})
	if who.clock < 0.10:
		visuals.append({"p":who.position-Vector2(0,who.elevation),"life":0.18,"max":0.18,"type":"landing","tint":Color("#8fe8de")})

func slash(who, combo: int) -> void:
	var point: Vector2 = who.position - Vector2(0,(40 if who.role == "boss" else 30)+who.altitude+who.elevation)
	if combo == 3:
		visuals.append({"p":who.position,"life":0.28,"max":0.28,"type":"ring"})
	var reach: float = T.SPECIAL_RADIUS if combo == 3 else who.combo_reach()
	if who != hero:
		reach = 67.0 if who.role == "boss" else 39.0
	visuals.append({"p":point,"life":0.13,"max":0.13,"reach":reach,"type":"slash","face":who.facing,"combo":combo,"hostile":who != hero})

func land_fx(point: Vector2) -> void:
	var wet := stage == 2 and floor_limit(point.x)-point.y < 17.0
	var dust := Color("#a0dcd4") if wet else (Color("#ffbf7a") if stage == 1 else (Color("#c7b8ff") if stage == 3 else Color("#f0d1a1")))
	particles(point,dust,9 if wet else 8)
	if not wet:
		particles(point+Vector2(7,0),Color("#cbb28e"),5)
	if wet:
		visuals.append({"p":point,"life":0.20,"max":0.20,"type":"splash"})
	else:
		visuals.append({"p":point+Vector2(0,-2),"life":0.22,"max":0.22,"type":"landing","tint":dust})
	# landing feel: subtle thump + micro shake (skip tiny/noisy repeats)
	if effect_budget <= 8:
		sound("step")
		shake = maxf(shake, 0.35)

func particles(point: Vector2, color: Color, count: int) -> void:
	effect_budget += 1
	var budget_limit := 10 if effective_quality >= 2 else (6 if effective_quality == 1 else 3)
	if effect_budget > budget_limit and count < 16:
		return
	if effective_quality == 0:
		count = maxi(2, count / 2)
	elif effective_quality == 1:
		count = maxi(3, int(count * 0.75))
	var emitter: CPUParticles2D
	for ready_emitter in emitters:
		if not ready_emitter.get_meta("busy",false):
			emitter = ready_emitter
			break
	if emitter == null:
		if emitters.size() >= 16:
			return
		emitter = CPUParticles2D.new()
		emitter.emitting = false
		emitter.lifetime = 0.28
		emitter.one_shot = true
		emitter.explosiveness = 0.94
		emitter.local_coords = true
		emitter.direction = Vector2.UP
		emitter.spread = 145
		emitter.gravity = Vector2(0,145)
		emitter.initial_velocity_min = 29
		emitter.initial_velocity_max = 98
		emitter.scale_amount_min = 1.0
		emitter.scale_amount_max = 3.0
		$Efectos.add_child(emitter)
		emitters.append(emitter)
		emitter.finished.connect(release_emitter.bind(emitter))
	emitter.set_meta("busy",true)
	emitter.position = point
	emitter.amount = count
	emitter.color = color
	emitter.restart()
	emitter.emitting = true

func release_emitter(emitter: CPUParticles2D) -> void:
	emitter.set_meta("busy",false)

func lose_life() -> void:
	bank -= 1
	if bank <= 0:
		mode = "over"
		set_music("over")
		save_record()
		return
	var interrupted := active
	if interrupted:
		score = wave_score
	for node in enemies:
		node.queue_free()
	enemies.clear()
	pending.clear()
	projectiles.clear()
	dangers.clear()
	set_music("stage"+str(stage))
	stars = maxi(stars,3)
	hero.health = hero.max_health
	hero.position = constrain(Vector2(camera_x+(175 if interrupted else 100),225),"hero",false)
	hero.velocity = Vector2.ZERO
	hero.altitude = 0
	hero.lift = 0
	hero.push = Vector2.ZERO
	hero.buffered = 0
	hero.queue_time = 0
	hero.reset_physics_interpolation()
	hero.invulnerable = 2
	hero.set_state("idle")
	active = false
	banner = 1.4
	if wave < Routes.GATES[stage].size() and (interrupted or hero.position.x > Routes.GATES[stage][wave]):
		start_wave()

func stage_clear() -> void:
	clear_bonus = maxi(0,500-int(sector_time)*5)
	score += 1000 + clear_bonus
	stats.clears += 1
	terminal_clock = 0
	mode = "clear"
	save_record()
	sound("seal_"+str(stage))
	visuals.append({"p":hero.position-Vector2(0,24),"life":0.5,"max":0.5,"type":"ring"})
	particles(hero.position-Vector2(0,24),Color("#a1e5cc"),18)

func next_stage() -> void:
	if stage == NAMES.size()-1:
		score += 1000 + stats.secrets*250
		mode = "win"
		set_music("win")
		clear_input()
		save_record()
		return
	var carry_health: int = hero.health
	var carry_focus: float = focus
	var carry_stars: int = stars
	fade = 0.64
	prepare_stage(stage+1)
	hero.health = mini(hero.max_health, maxi(carry_health, 4))
	focus = maxf(focus, carry_focus * 0.5)
	stars = maxi(stars, carry_stars)
	mode = "play"

func save_record() -> void:
	best = maxi(best,score)
	if no_save:
		return
	var data := ConfigFile.new()
	data.set_value("score","record",best)
	data.save("user://partida.cfg")

func build_audio() -> void:
	mix_bus = AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(mix_bus,"Mezcla")
	AudioServer.set_bus_send(mix_bus,"Master")
	music = AudioStreamPlayer.new()
	music.bus = &"Mezcla"
	music.volume_db = T.MUSIC_DB
	add_child(music)
	tail = AudioStreamPlayer.new()
	tail.bus = &"Mezcla"
	add_child(tail)
	var limiter := AudioEffectLimiter.new()
	limiter.ceiling_db = -1.0
	limiter.threshold_db = -1.0
	AudioServer.add_bus_effect(mix_bus,limiter)
	air = AudioStreamPlayer.new()
	air.bus = &"Mezcla"
	add_child(air)
	for key in SOUND_NAMES:
		clips[key] = load("res://assets/audio/"+key+".wav")
	for i in range(4):
		clips["seal_"+str(i)] = load("res://assets/audio/seal_"+str(i)+".wav")
		clips["foot_"+str(i)] = load("res://assets/audio/foot_"+str(i)+".wav")
	for i in range(8):
		var speaker := AudioStreamPlayer.new()
		speaker.bus = &"Mezcla"
		speaker.volume_db = T.SFX_DB
		add_child(speaker)
		voice.append(speaker)
	for i in range(5):
		var speaker := AudioStreamPlayer.new()
		speaker.bus = &"Mezcla"
		speaker.volume_db = T.SFX_DB + 8.5
		add_child(speaker)
		impact_voices.append(speaker)

func select_air(index: int) -> void:
	var loop: AudioStreamOggVorbis = load("res://assets/audio/air_"+str(index)+".ogg")
	loop.loop = true
	air.stream = loop
	air.volume_db = -24.0 if index == 2 else -26.0
	air.play()

func play_impact(kind: String, defeated: bool) -> void:
	var pitch := rng.randf_range(0.96, 1.06)
	var frame := Engine.get_physics_frames()
	# A wide attack can contact several enemies on the same tick.
	if frame == last_impact_frame:
		return
	last_impact_frame = frame
	var key := "down" if defeated else ("hit_heavy" if kind in ["finisher","dive","special"] else "hit")
	var player := impact_voices[next_impact_voice]
	next_impact_voice = (next_impact_voice + 1) % impact_voices.size()
	player.stream = clips[key]
	player.pitch_scale = pitch * (1.14 if kind == "shuriken" else 1.0)
	player.play()

func set_music(track: String) -> void:
	if track == music_id and music.playing:
		return
	if track in ["over", "win", "menu"] and air != null:
		air.stop()
	elif air != null and not air.playing and track.begins_with("stage"):
		select_air(stage)
	music_id = track
	var path := "res://assets/audio/menu.ogg"
	match track:
		"menu":
			path = "res://assets/audio/menu.ogg"
		"win":
			path = "res://assets/audio/win.ogg"
		"over":
			path = "res://assets/audio/over.ogg"
		_:
			if track.begins_with("boss") or track.begins_with("stage"):
				path = "res://assets/audio/%s.ogg" % track
	var stream: AudioStream = load(path)
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamMP3:
		stream.loop = true
	if music.playing and track != "menu":
		var swap := tail
		tail = music
		music = swap
		crossfade = 0.48
	else:
		tail.stop()
		crossfade = 0.0
	music.stream = stream
	var base := T.MUSIC_DB
	if track.begins_with("boss"):
		base += 1.5
	elif track.begins_with("stage"):
		base += 0.5
	elif track == "menu":
		base += 1.0
	music_level = base
	music.volume_db = -50.0 if crossfade > 0 else base
	music.play()

func mix_music(dt: float, paused: bool) -> void:
	duck = move_toward(duck,0.0,dt*11.0)
	var level := music_level - duck - (4.0 if paused else 0.0)
	if crossfade > 0.0:
		crossfade = maxf(0,crossfade-dt)
		var angle := crossfade*PI/0.96
		tail.volume_db = T.MUSIC_DB + linear_to_db(maxf(0.001,sin(angle)))
		level += linear_to_db(maxf(0.001,cos(angle)))
		if crossfade == 0.0:
			tail.stop()
	music.volume_db = level

func footstep() -> void:
	var speaker: AudioStreamPlayer = voice[voice_cursor % (voice.size()-2)]
	voice_cursor = (voice_cursor+1)%(voice.size()-2)
	speaker.stream = clips["foot_"+str(stage)]
	speaker.volume_db = T.SFX_DB-11
	foot_index = (foot_index+1)%4
	speaker.pitch_scale = [0.89,1.14,0.98,1.34][stage]*[0.97,1.03,1.0,1.05][foot_index]
	speaker.play()

func sound(key: String) -> void:
	if not clips.has(key):
		return
	sound_budget += 1
	if sound_budget > 6 and not (key in ["clear","warning","boss","pickup"]):
		return
	var speaker: AudioStreamPlayer
	if key.begins_with("seal_"):
		speaker = voice[-2]
	elif key in ["warning","trap","boss"]:
		speaker = voice[-1]
	elif key in ["clear","pickup","guard"]:
		speaker = voice[-2]
	else:
		speaker = voice[voice_cursor % (voice.size()-2)]
		voice_cursor = (voice_cursor+1)%(voice.size()-2)
	speaker.stream = clips[key]
	speaker.volume_db = T.SFX_DB+(2.5 if key == "warning" else 0.0)
	speaker.pitch_scale = 0.97 + rng.randf()*0.09
	if key.begins_with("seal_"):
		speaker.pitch_scale = 1.0
	speaker.play()
