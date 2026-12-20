extends SceneTree

# Run in a real physics_frame. Keep it out of the shipping project.
var failures := PackedStringArray()
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var game = load("res://src/main.tscn").instantiate()
	root.add_child(game)
	game.begin()
	game.set_physics_process(false)
	Engine.max_fps = 0
	var h = game.hero
	game.spawn("guard",0)
	var target = game.enemies[0]
	target.entry = 0
	target.set_state("approach")
	target.recovery = 4
	var dt := 1.0/120.0
	await physics_frame
	for offset in [Vector2(-9,0),Vector2(24,15),Vector2(45,0)]:
		target.position = h.position+offset
		check(game.strike(h,35,14,1,20,"combo") == 0,"Fuera de alcance "+str(offset))
	target.position = h.position+Vector2(29,0)
	target.elevation = 24
	check(game.strike(h,35,14,1,20,"combo") == 0,"Altura")
	target.elevation = 0
	game.actions.append("attack")
	for i in 7:
		game._physics_process(dt)
		await physics_frame
	check(target.health == 3 and h.sprite.frame == 0,"Anticipación sin daño")
	game._physics_process(dt)
	check(target.health == 2 and h.sprite.frame == 1 and h.did_hit,"Pose de impacto en el tick 8")
	check(game.freeze > 0 and game.shake > 0,"Hitstop")
	var clock: float = h.clock
	var at: Vector2 = target.position
	game.actions.append("attack")
	for i in 6:
		await physics_frame
		game._physics_process(dt)
		check(h.clock == clock and h.sprite.frame == 1 and target.position == at,"Pose congelada "+str(i))
	for i in 23:
		await physics_frame
		game._physics_process(dt)
	check(target.health == 2,"Un contacto por golpe")
	check(h.state == "attack" and h.combo == 1,"Entrada durante hitstop")
	h.set_state("land")
	h.clock = 0.07
	h.hero_action("attack")
	for i in 6:
		await physics_frame
		game._physics_process(dt)
	check(h.state == "attack","Entrada durante el aterrizaje")
	var box := Rect2(10,10,5,5)
	check(game.crosses_box(Vector2(0,12),Vector2(40,12),box),"Proyectil rápido")
	check(not game.crosses_box(Vector2(0,16),Vector2(40,16),box),"Disparo por carril libre")
	check(game.lane_detour(Vector2(1039,151),Vector2(1039,221),8.5).x < 0,"Rodeo por el extremo cercano")
	# A late arrival can enter the active blade, once, even at 60 Hz.
	h.combo = 0
	h.set_state("attack")
	h.facing = 1.0
	h.clock = h.contact_time()
	target.entry = 0.0
	target.health = 3
	target.altitude = 0
	target.position = h.position+Vector2(70,0)
	h.hero_step(dt)
	target.position = h.position+Vector2(25,0)
	h.clock += 1.0/60
	h.hero_step(dt)
	h.clock += 1.0/60
	h.hero_step(dt)
	check(target.health == 2,"Contacto tardío único")
	h.combo = 2
	h.set_state("attack")
	h.clock = 0.26
	h.hero_action("jump")
	check(h.queued_action == "jump" and h.queue_time > 0,"Salto en recuperación")
	h.set_state("idle")
	h.sim(dt)
	check(h.state == "jump" and h.sprite.frame == 0,"Despegue desde la cola")
	h.altitude = 0
	h.lift = 0
	h.dodge_timer = 0
	h.hero_action("dodge")
	h.clock = 0.12
	h.refresh_sprite()
	check(h.sprite.animation == &"dodge" and h.sprite.frame == 1,"Deslizamiento bajo")
	var focus_before: float = game.focus
	game.hurt_hero(1,Vector2.RIGHT)
	game.hurt_hero(1,Vector2.RIGHT)
	check(game.stats.evaded == 1 and game.focus == minf(100,focus_before+14),"Una recompensa por esquiva")
	game.stats.combo = 0
	game.string_hits = 0
	game.record_hit(target,"combo")
	game.record_hit(target,"combo")
	game.string_hits = 0
	game.record_hit(target,"combo")
	check(game.stats.combo == 2,"Máximo real tras romper una cadena")
	game.spawn("ranger",1)
	var ranger = game.enemies.back()
	ranger.entry = 0.0
	ranger.set_state("approach")
	ranger.position = Vector2(game.camera_x+617,220)
	h.position = Vector2(game.camera_x+598,275)
	ranger.enemy_step(dt)
	check(ranger.state == "flank","Arquero elige una salida lateral")
	ranger.position.x -= 10
	ranger.enemy_step(dt)
	check(ranger.state == "flank" and ranger.velocity.x < 0,"El arquero sostiene la salida al cruzar el umbral")
	game.pause()
	game.begin()
	check(not game.air.stream_paused and game.air.playing,"Reinicio sin silencio ambiental")
	check(game.camera_lift == 0 and game.kick == Vector2.ZERO,"Reinicio sin arrastre de cámara")
	game.set_process(false)
	for player in [game.music,game.tail,game.air]+game.voice+game.impact_voices:
		player.stop()
	for i in 18:
		OS.delay_msec(12)
		await process_frame
	game.queue_free()
	await process_frame
	print("COMBATE ",checks-failures.size(),"/",checks," ",failures)
	quit(0 if failures.is_empty() else 1)
