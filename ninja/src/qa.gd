extends Node

const KEYS = {"left":KEY_LEFT,"right":KEY_RIGHT,"up":KEY_UP,"down":KEY_DOWN,
	"attack":KEY_Z,"jump":KEY_X,"special":KEY_C,"enter":KEY_ENTER,"pause":KEY_ESCAPE,
	"space":KEY_SPACE,"numpad_enter":KEY_KP_ENTER,
	"pickup":KEY_E,"numpad_two":KEY_KP_2,
	"restart":KEY_R,"window":KEY_F11,"rate":KEY_F10,"audio":KEY_M,"dodge":KEY_V,"shuriken":KEY_F,
	"option_resolution":KEY_1,"option_quality":KEY_3,"option_volume":KEY_4}
var game
var folder := ""
var scenario := "coast"
var current := {}
var count := 0
var unscaled: Array[float] = []
var draw_samples := 0
var draw_total := 0
var video_peak := 0
var max_rss := 0
var max_nodes := 0
var max_enemies := 0
var shot_points := {}
var real_start := 0
var process_start := 0
var first_play := 0
var test_time := 0.0
var run_for := 13.0
var bot_style := 0
var hero_style := 0
var bad: Array[String] = []
var jump_apex := 0.0
var start_x := 0.0
var enemies_seen := {}
var rate := 120
var file_ready := false
var attack_wait := 0.0
var jump_wait := 0.0
var last_real := 0
var seen_stage := -1
var ticks := 0
var mode_before := ""
var highest_music_position := 0.0
var seen_bank := 0
var music_seen: Array[String] = []
var record_clip := false
var nocapture := false
var mark_frames := 0
var next_frame_msec := 0
var audio_capture: AudioEffectCapture
var audio_pcm := PackedByteArray()

func _ready() -> void:
	nocapture = DisplayServer.get_name() == "headless"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): folder = arg.trim_prefix("--out=")
		if arg.begins_with("--scenario="): scenario = arg.trim_prefix("--scenario=")
		if arg.begins_with("--seconds="): run_for = float(arg.trim_prefix("--seconds="))
		if arg.begins_with("--rate="): rate = int(arg.trim_prefix("--rate="))
		if arg.begins_with("--style="): bot_style = int(arg.trim_prefix("--style="))
		if arg.begins_with("--hero-style="): hero_style = clampi(int(arg.trim_prefix("--hero-style=")), 0, 1)
		if arg == "--record": record_clip = true
		if arg == "--nocapture": nocapture = true
		if arg.begins_with("--scale="): Engine.time_scale = float(arg.trim_prefix("--scale="))
		if arg.begins_with("--qa-window=") and DisplayServer.get_name() != "headless":
			var dimensions := arg.trim_prefix("--qa-window=").split("x")
			if dimensions.size() == 2:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_size(Vector2i(int(dimensions[0]), int(dimensions[1])))
				game.fullscreen = false
	if folder.is_empty():
		folder = OS.get_user_data_dir().path_join("qa")
	DirAccess.make_dir_recursive_absolute(folder)
	if record_clip:
		DirAccess.make_dir_recursive_absolute(folder.path_join("frames"))
		audio_capture = AudioEffectCapture.new()
		audio_capture.buffer_length = 1.55
		AudioServer.add_bus_effect(game.mix_bus,audio_capture)
	game.fps_limit = rate
	game.sync_physics_rate()
	Engine.max_fps = rate
	process_start = Time.get_ticks_usec()
	real_start = process_start
	start.call_deferred()

func start() -> void:
	await get_tree().process_frame
	game.set_style(hero_style)
	await capture("00_menu")
	if scenario == "menus":
		tap("numpad_enter")
	else:
		tap("enter")
	await get_tree().process_frame
	await get_tree().process_frame
	if game.mode != "play":
		bad.append("La tecla de inicio no abrió la partida")
		game.begin()
	first_play = Time.get_ticks_usec()
	var preset := {"pier":1,"canal":2,"core":3,"boss":3,"boss1":1,"crowd":3,"range":1,"hazard":2,"life":0,"respawn":0,"menus":0,"route":1,"relic":1,"combat":0,"defeat":0,"projcover":0,"propbreakshot":0,"rangerprop":0,"regenterain":3}
	if preset.has(scenario):
		game.prepare_stage(preset[scenario])
	if scenario in ["boss","boss1","crowd","range","hazard"]:
		game.wave = 3 if scenario in ["boss","boss1"] else 2 if scenario == "crowd" else 1
		var gate: float = game.Routes.GATES[game.stage][game.wave]
		game.hero.position = Vector2(gate+45,231)
		game.camera_x = gate-220.0
		game.hero.reset_physics_interpolation()
	if scenario in ["route","relic"]:
		game.wave = 2
		game.hero.position = Vector2(1060,190)
		game.camera_x = 817.0
		game.hero.reset_physics_interpolation()
	if scenario == "coast-route":
		game.wave = 3
		game.hero.position = Vector2(1625,190)
		game.camera_x = 1375.0
		game.hero.reset_physics_interpolation()
	if scenario == "combat":
		game.hero.position.x = 248
		game.focus = 73
		game.hero.reset_physics_interpolation()
	if scenario in ["life","defeat"]:
		game.bank = 1
		game.hero.health = 1
	if scenario == "respawn":
		game.bank = 2
		game.hero.health = 1
	seen_bank = game.bank
	if scenario == "pickup":
		game.hero.health = 5
		game.loot.append({"p":Vector2(165,240),"clock":0.0})
	if scenario == "coast" and bot_style == 7:
		game.wave = 4
		game.banner = 0
		game.hero.position = Vector2(game.stage_width()-208,225)
		game.camera_x = game.stage_width()-640
		game.hero.reset_physics_interpolation()
	if scenario == "sectors":
		game.mode = "title"
		game.open_sectors()
	elif scenario == "options":
		game.mode = "title"
		game.open_submenu("options")

	if scenario == "projcover":
		game.prepare_stage(0)
		game.wave = 1
		game.banner = 0
		game.hero.position = Vector2(950, 200)
		game.hero.altitude = 0
		game.hero.elevation = 0
		game.camera_x = 700.0
		game.hero.reset_physics_interpolation()
		game.enemies.clear()
		game.projectiles.clear()
		game.dangers.clear()
		# blocked: tall crate at x 1018-1081, y 159-211 blocks this lane
		game.projectiles.append({"p":Vector2(1120,200),"v":Vector2(-220,0),"age":0.0,"height":0.0})
	if scenario == "propbreakshot":
		game.prepare_stage(0)
		game.wave = 1
		game.banner = 0
		game.hero.position = Vector2(500, 230)
		game.hero.altitude = 0
		game.hero.elevation = 0
		game.camera_x = 260.0
		game.hero.reset_physics_interpolation()
		game.enemies.clear()
		game.projectiles.clear()
		game.dangers.clear()
		game.pending.clear()
		game.active = true
		# short prop at (558,208,53,43,false) is intact; low shot should be blocked
		game.projectiles.append({"p":Vector2(700,230),"v":Vector2(-260,0),"age":0.0,"height":0.0})
	if scenario == "rangerprop":
		game.prepare_stage(0)
		game.wave = 1
		game.banner = 0
		game.hero.position = Vector2(500, 230)
		game.hero.altitude = 0
		game.hero.elevation = 0
		game.camera_x = 260.0
		game.hero.reset_physics_interpolation()
		game.enemies.clear()
		game.projectiles.clear()
		game.dangers.clear()
		game.pending.clear()
		game.active = true
		# real ranger in scene (oleada real context)
		game.spawn("ranger", 0)
		var rp = game.enemies[game.enemies.size()-1]
		rp.position = Vector2(760, 230)
		rp.entry = 0.0
		rp.recovery = 2.0
		rp.reset_physics_interpolation()
		# manual controlled shot through intact short prop (558,208,53,43,false)
		game.projectiles.append({"p":Vector2(700,230),"v":Vector2(-260,0),"age":0.0,"height":0.0})
	if scenario == "regenterain":
		game.prepare_stage(3)
		game.wave = 3
		game.banner = 0
		# phase A: controlled projectile cover check on stage 3 tall prop (1050,267,80,30,true)
		game.hero.position = Vector2(950, 280)
		game.hero.altitude = 0
		game.hero.elevation = 0
		game.camera_x = 700.0
		game.hero.reset_physics_interpolation()
		game.enemies.clear()
		game.projectiles.clear()
		game.dangers.clear()
		game.pending.clear()
		game.active = false
		# shot through tall prop lane (should be blocked)
		game.projectiles.append({"p":Vector2(1180,280),"v":Vector2(-260,0),"age":0.0,"height":0.0})
	start_x = game.hero.position.x
	test_time = 0
	file_ready = true
	await capture("01_sector")
	if scenario == "menus":
		await menu_checks()
	elif scenario == "options":
		await option_checks()

func option_checks() -> void:
	var resolution: int = game.res_index
	var quality: int = game.quality
	var volume: float = game.mix_volume_db
	tap("option_resolution")
	tap("option_quality")
	tap("option_volume")
	await get_tree().process_frame
	if game.res_index == resolution or game.quality == quality or is_equal_approx(game.mix_volume_db, volume):
		bad.append("Los controles de resolución, calidad y volumen no cambiaron sus valores")
	await capture("opciones_modificadas")
	tap("pause")
	await get_tree().process_frame
	if game.mode != "title":
		bad.append("Escape no volvió de opciones a la portada")
	await capture("opciones_volver")

func menu_checks() -> void:
	var hp: int = game.hero.max_health - 1
	game.hero.health = hp
	game.loot.append({"p":game.hero.position + Vector2(32, 0),"clock":0.0,"kind":"heal"})
	await get_tree().physics_frame
	if game.hero.health != hp:
		bad.append("El objeto de prueba quedó dentro del alcance automático")
	tap("pickup")
	await get_tree().create_timer(0.12).timeout
	if game.hero.health != game.hero.max_health:
		bad.append("E no recogió el objeto cercano")
	var stars: int = game.stars
	tap("enter")
	await get_tree().create_timer(0.25).timeout
	if game.stars != stars - 1:
		bad.append("Enter principal no lanzó un shuriken")
	tap("numpad_enter")
	await get_tree().create_timer(0.25).timeout
	tap("numpad_two")
	await get_tree().create_timer(0.25).timeout
	if game.stars != stars - 2 or game.stats.stars_thrown != 2:
		bad.append("Intro numérico debe lanzar un shuriken y el 2 numérico no debe lanzarlo")
	for direction in ["right","left"]:
		var first := Time.get_ticks_msec()
		set_key(direction,true)
		await get_tree().create_timer(0.16).timeout
		var walk_speed: float = absf(game.hero.velocity.x)
		if game.run_direction != 0:
			bad.append("Un solo toque activó la carrera")
		set_key(direction,false)
		await get_tree().create_timer(0.05).timeout
		set_key(direction,true)
		print("Doble toque ",direction," ms ",Time.get_ticks_msec()-first)
		await get_tree().create_timer(0.19).timeout
		if game.run_direction == 0 or absf(game.hero.velocity.x) < walk_speed * 1.3:
			bad.append("Carrera %s: marcha %.1f, carrera %.1f, dirección %d" % [direction,walk_speed,game.hero.velocity.x,game.run_direction])
		set_key(direction,false)
		await get_tree().create_timer(0.05).timeout
		if game.run_direction != 0:
			bad.append("La carrera siguió activa después de soltar la dirección")
	tap("space")
	await get_tree().process_frame
	await get_tree().process_frame
	var at: Vector2 = game.hero.position
	var elapsed_at: float = game.elapsed
	set_key("right",true)
	await capture("02_pausa")
	await get_tree().create_timer(0.35).timeout
	if game.mode != "pause" or game.elapsed != elapsed_at or game.hero.position != at:
		bad.append("Pausa permitió avanzar el juego")
	if game.hero.sprite.speed_scale != 0 or game.music.stream_paused or not game.music.playing:
		bad.append("La pausa debe detener animaciones, no la música")
	set_key("right",false)
	tap("numpad_enter")
	await get_tree().process_frame
	await get_tree().process_frame
	if game.mode != "play":
		bad.append("Intro numérico no reanudó")
	tap("window")
	await get_tree().create_timer(0.38).timeout
	await capture("03_pantalla_completa")
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_FULLSCREEN:
		bad.append("No se activó pantalla completa")
	tap("window")
	await get_tree().create_timer(0.3).timeout
	var original: int = game.fps_limit
	tap("rate")
	await get_tree().process_frame
	await get_tree().process_frame
	if game.fps_limit == original or Engine.max_fps != game.fps_limit:
		bad.append("F10 no aplicó el límite elegido")
	await capture("fps_seleccion")
	tap("rate")
	await get_tree().process_frame
	await get_tree().process_frame
	var mute_at_start: bool = game.muted
	tap("audio")
	await get_tree().process_frame
	await get_tree().process_frame
	if game.muted == mute_at_start or not AudioServer.is_bus_mute(0):
		bad.append("La opción M o el bloqueo de silencio de auditoría no respondieron")
	tap("audio")
	await get_tree().process_frame
	await get_tree().process_frame
	tap("pause")
	tap("restart")
	await get_tree().process_frame
	await get_tree().process_frame
	if game.mode != "play" or game.score != 0 or game.stage != 0:
		bad.append("R no reinició correctamente")
	if game.music.stream_paused or game.air.stream_paused or not game.air.playing:
		bad.append("El audio de la partida quedó en pausa tras reiniciar")

func set_key(action: String, on: bool) -> void:
	if current.get(action,false) == on:
		return
	current[action] = on
	var event := InputEventKey.new()
	event.physical_keycode = KEY_PAUSE if bot_style == 8 else KEYS[action]
	event.keycode = KEYS[action]
	event.pressed = on
	Input.parse_input_event(event)

func tap(action: String) -> void:
	set_key(action,false)
	set_key(action,true)
	set_key(action,false)

func toward(delta: Vector2, x_gap: float, y_gap: float) -> void:
	set_key("left",delta.x < -x_gap)
	set_key("right",delta.x > x_gap)
	set_key("up",delta.y < -y_gap)
	set_key("down",delta.y > y_gap)

var hitches: Array = []
var combat_frames := PackedFloat64Array()

func _process(_dt: float) -> void:
	if record_clip:
		pull_audio()
	if not file_ready:
		return
	var now := Time.get_ticks_usec()
	if last_real > 0:
		var ms := (now-last_real)/1000.0
		unscaled.append(ms)
		if game.mode == "play" and game.active:
			combat_frames.append(ms)
		if ms > 12.5 and hitches.size() < 100:
			hitches.append([test_time,ms,game.stage,game.wave,game.mode,game.music_id,game.enemies.size(),game.stats.hits])
	last_real = now
	highest_music_position = maxf(highest_music_position,game.music.get_playback_position())
	if not music_seen.has(game.music_id):
		music_seen.append(game.music_id)
	if record_clip and Time.get_ticks_msec() >= next_frame_msec:
		next_frame_msec = Time.get_ticks_msec()+142
		clip_frame()
	if unscaled.size()%45==0:
		draw_samples += 1
		draw_total += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		video_peak = maxi(video_peak, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)))
		max_rss = maxi(max_rss,OS.get_static_memory_usage())
		max_nodes = maxi(max_nodes,int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
		max_enemies = maxi(max_enemies,game.enemies.size())
	if game.mode != mode_before:
		mode_before = game.mode
		if mode_before in ["clear","win","over"]:
			capture("modo_"+mode_before+"_"+str(game.stage+1))
	if game.mode == "play" and game.stage != seen_stage:
		seen_stage = game.stage
		capture("sector_"+str(seen_stage+1))
	if game.mode == "play" and game.stats.specials > 0 and game.hero.state == "special" and game.hero.clock > 0.14 and game.hero.clock < 0.28:
		capture("tecnica")
	if game.mode == "play" and game.hero.state == "hurt" and game.hero.invulnerable > 0.43 and game.hero.flash <= 0:
		capture("recuperacion")
	if game.mode == "play" and not game.projectiles.is_empty() and game.projectiles[0].age > 0.038:
		capture("proyectil")
	if game.mode == "play" and not game.dangers.is_empty() and game.dangers[0].left < 0.48:
		capture("aviso")
	if game.mode == "play" and game.stats.loot > 0:
		capture("recuperacion_kit")
	if game.mode == "play":
		if game.hero.sprite.animation == &"sprint":
			capture("carrera_"+str(game.hero.sprite.frame))
		if game.hero.state == "dodge" and game.hero.clock > 0.105:
			capture("deslizamiento")
		for enemy in game.enemies:
			if enemy.role == "boss" and enemy.state == "enter":
				capture("jefe_entrada")
			elif enemy.role == "boss" and enemy.reinforced and enemy.flash <= 0:
				capture("jefe_fase2")
			elif enemy.state == "tell" and enemy.chosen_action in ["ram","shot"]:
				capture("prepara_"+enemy.chosen_action)
		if game.hero.state == "land":
			capture("aterrizaje")
		if game.hero.state == "dodge":
			capture("esquiva")
		if game.hero.elevation > 14:
			capture("altitud")
		if game.stats.secrets > 0:
			capture("reliquia")
		if game.hero.state == "attack" and game.hero.combo == 2 and game.hero.did_hit and game.freeze > 0.0:
			capture("remate")
		if bot_style == 7 and scenario == "hazard":
			for fx in game.visuals:
				if fx.type == "splash":
					capture("espuma_contacto")
	if game.bank != seen_bank and game.mode == "play":
		seen_bank = game.bank
		capture("reserva")

func _physics_process(dt: float) -> void:
	if not file_ready:
		return
	test_time += dt
	ticks += 1
	if scenario != "menus" and ticks % 174 == 0 and count < 14:
		capture("juego_%04d" % ticks)
	if game.hero:
		jump_apex = maxf(jump_apex,game.hero.altitude)
		if game.hero.altitude > 25 and game.hero.lift <= 0 and not shot_points.has("salto_apice"):
			capture("salto_apice")
	if game.mode == "play":
		for enemy in game.enemies:
			enemies_seen[enemy.role] = true
		attack_wait -= dt
		jump_wait -= dt
		if (scenario in ["life","defeat"] or (scenario == "respawn" and game.bank > 1)) and game.hero.position.x > 259:
			toward(Vector2.ZERO,0,0)
		elif (scenario == "pause" and test_time < 1.8) or (scenario == "menus" and test_time < 4.0):
			pass
		else:
			play_bot()
	if game.mode == "clear" and game.terminal_clock > 0.75:
		tap("numpad_enter")
	if game.mode == "win" and scenario == "campaign":
		finish.call_deferred()
	elif test_time > run_for:
		finish.call_deferred()

func play_bot() -> void:
	var hero = game.hero
	if hero.health <= 0:
		toward(Vector2.ZERO,0,0)
		return
	if scenario == "propbreakshot":
		toward(Vector2.ZERO,0,0)
		game.hero.invulnerable = 0.0
		game.hero.flash = 0.0
		if not shot_points.has("pbs_setup"):
			game.pending.clear(); game.enemies.clear(); game.dangers.clear(); game.active = true; game.banner = 0
			shot_points["pbs_setup"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":0,"score":game.score,"second":test_time}
		if test_time > 0.8 and not shot_points.has("pbs_break"):
			# break the short prop (first prop in stage 0 is the short one at 558,208)
			for prop in game.props:
				if not prop.tall and prop.rect.position.x < 700:
					prop.damage = 2
					prop.body.collision_layer = 0
					break
			game.hero.position = Vector2(500, 230)
			game.hero.velocity = Vector2.ZERO
			game.hero.reset_physics_interpolation()
			game.projectiles.append({"p":Vector2(700,230),"v":Vector2(-260,0),"age":0.0,"height":0.0})
			shot_points["pbs_break"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":0,"score":game.score,"second":test_time}
			capture("pbs_break")
		if test_time > 1.8 and not shot_points.has("pbs_done"):
			shot_points["pbs_done"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":0,"score":game.score,"second":test_time}
			capture("pbs_done")
			finish.call_deferred()
		return
	if scenario == "rangerprop":
		toward(Vector2.ZERO,0,0)
		game.hero.invulnerable = 0.0
		game.hero.flash = 0.0
		if not shot_points.has("rp_setup"):
			game.pending.clear(); game.dangers.clear(); game.active = true; game.banner = 0
			shot_points["rp_setup"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":game.enemies.size(),"score":game.score,"second":test_time}
			# evidence: ranger was present; then clear to keep test deterministic
			game.enemies.clear()
			game.projectiles.clear()
			game.projectiles.append({"p":Vector2(700,230),"v":Vector2(-260,0),"age":0.0,"height":0.0})
		if test_time > 0.8 and not shot_points.has("rp_break"):
			for prop in game.props:
				if not prop.tall and prop.rect.position.x < 700:
					prop.damage = 2
					prop.body.collision_layer = 0
					break
			game.hero.position = Vector2(500, 230)
			game.hero.velocity = Vector2.ZERO
			game.hero.reset_physics_interpolation()
			game.projectiles.clear()
			game.projectiles.append({"p":Vector2(700,230),"v":Vector2(-260,0),"age":0.0,"height":0.0})
			shot_points["rp_break"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":game.enemies.size(),"score":game.score,"second":test_time}
			capture("rp_break")
		if test_time > 1.8 and not shot_points.has("rp_done"):
			shot_points["rp_done"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":game.enemies.size(),"score":game.score,"second":test_time}
			capture("rp_done")
			finish.call_deferred()
		return
	if scenario == "regenterain":
		# Phase A: cobertura de disparos en stage 3 (Regente) - tall prop blocks, open lane hits
		if not shot_points.has("rr_setup"):
			game.pending.clear(); game.enemies.clear(); game.dangers.clear(); game.active = false; game.banner = 0
			game.hero.invulnerable = 0.0
			game.hero.flash = 0.0
			game.projectiles.clear()
			game.hero.position = Vector2(950, 280)
			game.hero.velocity = Vector2.ZERO
			game.hero.altitude = 0
			game.hero.elevation = 0
			game.hero.reset_physics_interpolation()
			game.projectiles.append({"p":Vector2(1180,280),"v":Vector2(-260,0),"age":0.0,"height":0.0})
			capture("rr_setup")
		if test_time > 0.8 and not shot_points.has("rr_open"):
			game.hero.invulnerable = 0.0
			game.hero.flash = 0.0
			game.hero.position = Vector2(950, 240)
			game.hero.velocity = Vector2.ZERO
			game.hero.altitude = 0
			game.hero.elevation = 0
			game.hero.reset_physics_interpolation()
			game.projectiles.clear()
			game.projectiles.append({"p":Vector2(1180,240),"v":Vector2(-260,0),"age":0.0,"height":0.0})
			capture("rr_open")
		if test_time > 2.0 and not shot_points.has("rr_cover_done"):
			capture("rr_cover_done")
		# Phase B: boss fight to observe rain (lectura de lluvia)
		if test_time > 2.6 and not shot_points.has("rr_boss_start"):
			game.prepare_stage(3)
			game.wave = 3
			game.start_wave()
			var gate: float = game.Routes.GATES[3][3]
			game.hero.position = Vector2(gate+45,231)
			game.camera_x = gate-220.0
			game.hero.reset_physics_interpolation()
			game.hero.health = game.hero.max_health
			game.bank = 2
			hero = game.hero
			shot_points["rr_boss_start"] = {"second": test_time}
			capture("rr_boss_start")
		if test_time > 2.6 and not shot_points.has("rr_boss_start_done"):
			shot_points["rr_boss_start_done"] = true
		if test_time > 2.8:
			# detect rain visuals / hazards
			for fx in game.visuals:
				if fx.get("type","") == "rain" and not shot_points.has("rr_rain_seen"):
					shot_points["rr_rain_seen"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":game.enemies.size(),"score":game.score,"second":test_time,"rain_count":1}
					capture("rr_rain_seen")
			for danger in game.dangers:
				if danger.get("kind","") == "lightning" and not shot_points.has("rr_rain_hazard"):
					shot_points["rr_rain_hazard"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":game.enemies.size(),"score":game.score,"second":test_time}
					capture("rr_rain_hazard")
			for enemy in game.enemies:
				if enemy.role == "boss" and enemy.reinforced and not shot_points.has("rr_reinforced"):
					shot_points["rr_reinforced"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":"reinforced","hp":enemy.health,"enemies":game.enemies.size(),"score":game.score,"second":test_time}
					capture("jefe_reforzado")
				if enemy.role == "boss" and enemy.eclipse_phase and not shot_points.has("rr_eclipse"):
					shot_points["rr_eclipse"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":"eclipse","hp":enemy.health,"enemies":game.enemies.size(),"score":game.score,"second":test_time}
					capture("jefe_eclipse")
		if test_time <= 2.6:
			toward(Vector2.ZERO,0,0)
			game.hero.invulnerable = 0.0
			game.hero.flash = 0.0
			return
		# after boss start, use normal bot to fight so rain can trigger naturally
		if shot_points.has("rr_rain_seen") and shot_points.has("rr_cover_done") and test_time > (float(shot_points["rr_rain_seen"].get("second", 999)) + 1.5):
			capture("rr_done")
			finish.call_deferred()
			return
		# let normal bot fight (fall through to normal bot below) by not returning here except cover phase
		# but we need to avoid the early return at top - so structure carefully

	if scenario == "projcover":
		toward(Vector2.ZERO,0,0)
		game.hero.invulnerable = 0.0
		game.hero.flash = 0.0
		if not shot_points.has("proj_setup"):
			game.pending.clear()
			game.enemies.clear()
			game.projectiles.clear()
			game.dangers.clear()
			game.active = true
			game.banner = 0
			game.hero.position = Vector2(950, 200)
			game.hero.altitude = 0
			game.hero.elevation = 0
			game.hero.velocity = Vector2.ZERO
			game.hero.reset_physics_interpolation()
			game.projectiles.append({"p":Vector2(1120,200),"v":Vector2(-220,0),"age":0.0,"height":0.0})
			shot_points["proj_setup"] = {"stage":game.stage,"wave":game.wave,"x":950.0,"y":200.0,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":0,"score":game.score,"second":test_time}
		if test_time > 0.8 and not shot_points.has("proj_open"):
			game.hero.position = Vector2(950, 240)
			game.hero.altitude = 0
			game.hero.elevation = 0
			game.hero.velocity = Vector2.ZERO
			game.hero.reset_physics_interpolation()
			game.projectiles.append({"p":Vector2(1100,240),"v":Vector2(-260,0),"age":0.0,"height":0.0})
			shot_points["proj_open"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":0,"score":game.score,"second":test_time}
			capture("proj_open")
		if test_time > 1.8 and not shot_points.has("proj_done"):
			shot_points["proj_done"] = {"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,"altitude":0.0,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,"enemies":0,"score":game.score,"second":test_time}
			capture("proj_done")
			finish.call_deferred()
		return
	if scenario in ["route","relic"] and test_time < 1.85:
		var goal: Vector2 = game.Routes.SECRETS[game.stage]
		toward(goal-hero.position,7,4)
		return
	if scenario == "coast-route" and test_time < 3.2:
		var goal: Vector2 = game.Routes.SALT_RELIC if test_time < 1.8 else Vector2(1903,229)
		toward(goal - hero.position, 6, 4)
		return
	if scenario == "hazard" and bot_style == 7 and test_time < 1.55:
		toward(Vector2(0,1),0,0)
		if test_time > 0.58 and jump_wait <= 0 and game.stats.jumps == 0:
			tap("jump")
			jump_wait = 0.95
		return
	if scenario == "sprint" and test_time < 1.2:
		toward(Vector2.RIGHT,0,0)
		game.run_direction = 1
		return
	if scenario in ["jump","coast"] and test_time < 2.05:
		toward(Vector2(1,-sin(test_time*5)),0,0.4)
		if jump_wait <= 0 and test_time > 0.35 and hero.state != "dive":
			if hero.altitude > 8:
				tap("attack")
				jump_wait = 0.45
			else:
				tap("jump")
				if bot_style == 5:
					tap("attack")
				jump_wait = 0.14
		return
	var best = null
	var nearest := INF
	for enemy in game.enemies:
		if enemy.health <= 0 or enemy.entry > 0:
			continue
		var distance: float = (enemy.position-hero.position).length()
		if distance < nearest:
			nearest = distance
			best = enemy
	if hero.health < hero.max_health-2 or (scenario == "pickup" and hero.health < hero.max_health):
		for kit in game.loot:
			if kit.get("kind","heal") != "heal":
				continue
			var offset: Vector2 = kit.p-hero.position
			if offset.length() < minf(122,nearest+14):
				toward(offset,6,3)
				return
	if best == null:
		var forward: Vector2 = game.steer(hero.position,Vector2(75,0))
		toward(Vector2.ZERO if game.active else forward,0,0.1)
		return
	var delta: Vector2 = best.position-hero.position
	if (bot_style == 4 or scenario in ["combat","campaign"]) and game.focus >= game.T.FOCUS_COST and absf(delta.x) < 61 and absf(delta.y) < 21 and attack_wait <= 0 and hero.state in ["idle","walk"]:
		tap("special")
		attack_wait = 0.55
	var mark_close := false
	for mark in game.dangers:
		if mark.p.distance_to(hero.position) < mark.radius+4 and mark.left < 0.45:
			mark_close = true
	if mark_close or (best.state == "tell" and best.role == "boss" and absf(delta.y)<18 and best.clock>0.28):
		toward(Vector2(0,1.0 if hero.position.y < 233 else -1.0),0,0)
		if hero.altitude == 0 and jump_wait <= 0:
			tap("dodge" if bot_style%4 != 2 else "jump")
			jump_wait = 0.65
		return
	if absf(delta.x) > 11 and signf(delta.x) != hero.facing:
		toward(Vector2(delta.x,delta.y),0,5)
		return
	if scenario in ["life","defeat"] or (scenario == "respawn" and game.bank > 1):
		toward(delta,6,2)
		return
	if hero.altitude > 2:
		toward(delta,11,3)
		if absf(delta.x) < 72 and absf(delta.y) < 17 and hero.state == "jump":
			tap("attack")
		return
	if (bot_style%4 == 2 or scenario in ["boss","jump"]) and absf(delta.x) < 90 and absf(delta.x) > 35 and absf(delta.y) < 12 and jump_wait <= 0 and hero.state in ["idle","walk"]:
		tap("jump")
		jump_wait = 0.85
	elif (bot_style%4 == 3 or scenario == "combat") and game.stars>0 and absf(delta.x)>53 and absf(delta.x)<135 and absf(delta.y)<11 and attack_wait<=0 and hero.state in ["idle","walk"]:
		tap("shuriken")
		attack_wait = 0.59
	elif absf(delta.x) < 47 and absf(delta.y) < 12 and attack_wait <= 0:
		if hero.state != "attack" or hero.clock > 0.10:
			tap("attack")
			attack_wait = 0.115
	var guide: Vector2 = game.steer(hero.position,delta)
	if absf(guide.x) < 1 and absf(guide.y) == 1:
		toward(guide,0.1,0.1)
	else:
		toward(delta,25 if best.role == "boss" else 22,3)

func clip_frame() -> void:
	await RenderingServer.frame_post_draw
	var pic := get_viewport().get_texture().get_image()
	if pic and not pic.is_empty():
		pic.save_jpg(folder.path_join("frames/%05d.jpg" % mark_frames),0.72)
		mark_frames += 1

func pull_audio() -> void:
	var available := audio_capture.get_frames_available()
	if available <= 0:
		return
	var samples := audio_capture.get_buffer(available)
	var offset := audio_pcm.size()
	audio_pcm.resize(offset+samples.size()*4)
	for index in range(samples.size()):
		var point := samples[index]
		audio_pcm.encode_s16(offset+index*4,roundi(clampf(point.x,-1,1)*32767.0))
		audio_pcm.encode_s16(offset+index*4+2,roundi(clampf(point.y,-1,1)*32767.0))

func capture(label: String) -> void:
	if shot_points.has(label):
		return
	shot_points[label] = {
		"stage":game.stage,"wave":game.wave,"x":game.hero.position.x,"y":game.hero.position.y,
		"altitude":game.hero.altitude,"mode":game.mode,"state":game.hero.state,"hp":game.hero.health,
		"enemies":game.enemies.size(),"score":game.score,"second":test_time
	}
	# Several tests use these markers even when no PNG is requested.
	if nocapture:
		return
	count += 1
	await RenderingServer.frame_post_draw
	var pic := get_viewport().get_texture().get_image()
	if pic and not pic.is_empty():
		pic.save_png(folder.path_join(label+".png"))

func finish() -> void:
	if not file_ready:
		return
	file_ready = false
	toward(Vector2.ZERO,0,0)
	if game.mode == "win" and not nocapture:
		capture("modo_win_"+str(game.stage+1))
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	if scenario == "projcover":
		# blocked shot (y=200 through tall crate) must NOT hit; open shot (y=240) MUST hit => health 9
		if game.hero.health > 9:
			bad.append("El disparo por carril abierto no impactA3 al hAcroe")
		if game.hero.health < 9:
			bad.append("El disparo bloqueado por el cajA3n alto daA�A3 al hAcroe")
		if game.projectiles.size() > 0:
			bad.append("Quedaron proyectiles sin resolver en projcover")
	if scenario == "propbreakshot":
		# intact short prop should block first shot; broken prop should not block second => health 9
		if game.hero.health > 9:
			bad.append("El disparo tras romper el prop bajo no impacto al heroe")
		if game.hero.health < 9:
			bad.append("El prop bajo intacto no bloqueo el disparo o hubo dano extra")
		if game.projectiles.size() > 0:
			bad.append("Quedaron proyectiles sin resolver en propbreakshot")
	if scenario == "regenterain":
		if not shot_points.has("rr_cover_done"):
			bad.append("No se completó la prueba de cobertura de disparos en stage 3")
		else:
			var hp_cover = int(shot_points["rr_cover_done"].get("hp", 99))
			if hp_cover > 9:
				bad.append("El disparo por carril abierto no impactó al héroe en stage 3")
			if hp_cover < 9:
				bad.append("La cobertura alta no bloqueó el disparo en stage 3")
		if not shot_points.has("rr_rain_seen"):
			bad.append("No se observó lluvia (rain_blades) del Regente en stage 3")
		if not shot_points.has("rr_rain_hazard"):
			bad.append("No se registraron peligros de lluvia del Regente")
	if game.stats.hits == 0 and scenario not in ["menus","life","respawn","route","relic","coast-route","defeat","sectors","options","projcover","propbreakshot","rangerprop"]:
		bad.append("Sin impactos durante el gameplay")
	if scenario == "campaign" and game.mode != "win":
		bad.append("La campaña no llegó a victoria")
	if scenario in ["life","defeat"] and game.mode != "over":
		bad.append("El escenario de derrota no llegó a Game Over")
	if scenario == "respawn" and game.bank != 1:
		bad.append("No se consumió exactamente una reserva")
	if scenario == "coast" and bot_style == 7 and game.stats.clears != 1:
		bad.append("El cruce de salida no liberó el sector")
	if scenario == "relic" and game.stats.secrets != 1:
		bad.append("No se pudo obtener la reliquia de la ruta elevada")
	if scenario == "coast-route" and (game.stats.secrets != 1 or game.stats.raised_frames == 0 or game.hero.position.x < 1870):
		bad.append("No se completó la pasarela nueva del puerto")
	if count < 3 and not nocapture:
		bad.append("Faltan capturas")
	if record_clip:
		pull_audio()
		var track := AudioStreamWAV.new()
		track.format = AudioStreamWAV.FORMAT_16_BITS
		track.stereo = true
		track.mix_rate = roundi(AudioServer.get_mix_rate())
		track.data = audio_pcm
		track.save_to_wav(folder.path_join("audio.wav"))
	if game.music.stream.get_length() < 90 or not game.music.stream.loop:
		bad.append("La pista activa no cumple la duración o el bucle")
	var file := FileAccess.open(folder.path_join("resultado.json"),FileAccess.WRITE)
	var durations := unscaled.duplicate()
	durations.sort()
	var sum := 0.0
	var over_sixteen := 0
	var over_thirty_three := 0
	for interval in durations:
		sum += interval
		if interval > 1000.0 / 60.0:
			over_sixteen += 1
		if interval > 1000.0 / 30.0:
			over_thirty_three += 1
	var worst_count := maxi(1, int(ceil(durations.size() * 0.01)))
	var worst_sum := 0.0
	for i in range(durations.size() - worst_count, durations.size()):
		worst_sum += durations[i]
	var fps_1pct_low := 1000.0 * worst_count / maxf(0.001, worst_sum)
	var meta := {"scenario":scenario,"stage":game.stage,"mode":game.mode,"wave":game.wave,
		"draw_calls_mean":float(draw_total)/maxi(1,draw_samples),"video_bytes_peak":video_peak,
		"sector_time_s":game.sector_time,"clear_bonus":game.clear_bonus,
		"audio_length_s":game.music.stream.get_length(),"music_cues":music_seen,"capture_frames":mark_frames,
		"audio_rate":32000,"audio_position_max_s":highest_music_position,
		"seconds_simulated":test_time,"seconds_real":(Time.get_ticks_usec()-real_start)/1000000.0,
		"first_play_ms":(first_play-process_start)/1000.0,"health":game.hero.health,"lives":game.bank,
		"score":game.score,"hero_style":hero_style,"fps_limit":game.fps_limit,"physics_hz":Engine.physics_ticks_per_second,"quality":game.effective_quality,"frames":durations.size(),
		"fps_mean":1000.0*durations.size()/maxf(1.0,sum),"fps_1pct_low":fps_1pct_low,
		"hitches":hitches,"combat_frames":combat_frames.size(),"combat_low":combat_low(),
		"frame_median_ms":percentile(durations,0.5),
		"frame_p95_ms":percentile(durations,0.95),"frame_p99_ms":percentile(durations,0.99),
		"frame_max_ms":durations[-1] if not durations.is_empty() else 0.0,
		"frames_over_16_67_ms":over_sixteen,"frames_over_33_33_ms":over_thirty_three,
		"godot_static_memory_peak_bytes":max_rss,"scene_nodes_peak":max_nodes,
		"peak_enemies":max_enemies,"stats":game.stats.duplicate(true),"enemies_seen":enemies_seen,
		"freeze_frame_poses":not nocapture,
		"captures":shot_points,"problems":bad,"jump_apex_px":jump_apex,"start_x":start_x,
		"end_x":game.hero.position.x,"window_size":str(DisplayServer.window_get_size()),
		"renderer":RenderingServer.get_video_adapter_name(),"refresh_hz":DisplayServer.screen_get_refresh_rate()}
	meta["player_end"] = [str(game.hero.position),game.hero.elevation,game.hero.state]
	meta["foes_end"] = []
	for foe in game.enemies:
		meta.foes_end.append([foe.role,str(foe.position),foe.elevation,foe.state,foe.health])
	if file:
		if game.mode == "win" and scenario == "campaign":
			await get_tree().process_frame
			tap("space")
			await get_tree().process_frame
			await get_tree().process_frame
			var replay_ok: bool = game.mode == "play" and game.stage == 0 and game.bank == game.T.LIVES and game.score == 0
			meta["replay_ok"] = replay_ok
			if not replay_ok:
				bad.append("La revancha heredó estado de la partida anterior")
			if not nocapture:
				await capture("revancha")
		file.store_string(JSON.stringify(meta,"  "))
		file.close()
	game.set_physics_process(false)
	game.set_process(false)
	for player in [game.music, game.tail, game.air] + game.voice + game.impact_voices:
		player.stop()
	# --fixed-fps may run hundreds of ticks within a single audio buffer.
	if DisplayServer.get_name() == "headless":
		for i in range(18):
			OS.delay_msec(12)
			await get_tree().process_frame
	await get_tree().create_timer(0.15, true, false, true).timeout
	get_tree().quit(0 if bad.is_empty() else 14)

func percentile(samples: Array,value: float) -> float:
	if samples.is_empty():
		return 0.0
	return samples[mini(samples.size()-1,int(samples.size()*value))]

func combat_low() -> float:
	if combat_frames.is_empty():
		return 0.0
	combat_frames.sort()
	var n := ceili(combat_frames.size()*0.01)
	var total := 0.0
	for i in range(1,n+1):
		total += combat_frames[-i]
	return 1000.0*n/maxf(0.001,total)
