extends CharacterBody2D

const T = preload("res://src/tuning.gd")
const ATLAS_PATHS := {
	"bronce": "res://assets/scenery/bronce.png",
	"sombra": "res://assets/scenery/sombra.png",
	"ren": "res://assets/scenery/ren.png",
	"guard": "res://assets/scenery/guard.png",
	"ranger": "res://assets/scenery/ranger.png",
	"heavy": "res://assets/scenery/heavy.png",
	"regent": "res://assets/scenery/regent.png",
}
static var _atlas_cache: Dictionary = {}
const MOTION := preload("res://assets/scenery/ren_motion.png")
const WALK_ATLAS := preload("res://assets/scenery/ren_walk_atlas.png")
const RUN_ATLAS := preload("res://assets/scenery/ren_run_atlas.png")
# Additional 512 px cells. Register each sole to the 352 px sheet's baseline.
const SOLES := [470,444,472,444,437,433]
const REN_FRAMES := {
	"idle": [0, 1], "walk": [100,101,102,103,104,105,106,107,108,109], "strike": [4, 5, 6],
	"strike2": [6, 5, 1], "strike3": [4, 5, 6, 1], "sprint": [200,201,202,203,204,205,206,207,208,209,210,211], "jump": [16,7,15], "dive": [8],
	"hurt": [10], "down": [11], "tell": [4], "land": [15, 0],
	"dodge": [15, 17, 15], "cast": [4, 5, 0], "special": [4, 5, 6, 0],
}
const ENEMY_FRAMES := {
	"idle": [0], "walk": [1, 2], "strike": [3, 4, 5],
	"strike2": [3, 4, 5], "strike3": [3, 4, 5], "jump": [6], "dive": [6],
	"hurt": [7,5], "down": [7,8,5], "tell": [0,3,6], "land": [5, 0],
	"dodge": [6, 0], "cast": [3, 4, 5], "special": [3, 4, 5],
}
const FRAMES = {
	"idle": [0, 1], "walk": [2, 3, 4, 5], "strike": [6, 7, 8],
	"strike2": [9, 10, 11], "strike3": [16, 17, 7], "jump": [12], "dive": [13],
	"hurt": [14], "down": [15], "tell": [18, 19, 22], "land": [18, 0],
	"dodge": [20,21,18], "cast": [6,23,19], "special": [22,17,23,11]
}
const RATES = {"idle": 3, "walk": 10, "strike": 13, "strike2": 13, "strike3": 15, "tell": 9, "land": 16, "dodge": 14, "cast": 17, "special": 12}

const STAGE_TINT := [Color(1.0,0.98,0.94), Color(0.96,1.0,0.94), Color(0.94,0.97,1.05), Color(1.0,0.95,1.02)]
var world
var skin := 0
var role := "hero"
var approach_speed := T.ENEMY_SPEED
var sprite: AnimatedSprite2D
var health := T.PLAY_HEALTH
var max_health := T.PLAY_HEALTH
var state := "idle"
var clock := 0.0
var altitude := 0.0
var lift := 0.0
var elevation := 0.0
var dive_landing := false
var dodge_timer := 0.0
var dodge_direction := Vector2.ZERO
var evade_credit := false
var facing := 1.0
var invulnerable := 0.0
var recovery := 0.0
var combo := 0
var buffered := 0.0
var did_hit := false
var retreat := 1.0
var phase := 0
var push := Vector2.ZERO
var entry := 0.0
var flash := 0.0
var armor_delay := 0.0
var reinforced := false
var eclipse_phase := false
var footmark := 0
var stride := 0.0
var queued_action := ""
var queue_time := 0.0
var display_health := 0.0
var shadow_height := -1.0
var was_marked := false
var last_pose := -1
var unique_hits: Dictionary = {}
var chosen_action := ""
var echo_target := Vector2.ZERO
var outline_sprite: Sprite2D
var has_painted_art := false
var outline_key: StringName = &""
var outline_frame := -1
var juggle := 0
var guard_timer := 0.0
var boss_phase := 1
var rage := false
var _smooth_x := 1.0
var _smooth_y := 1.0
var _smooth_lean := 0.0
var _smooth_bob := 0.0

static var sheets: Dictionary = {}

func half_width() -> float:
	return 14.0 if role == "boss" else 8.5

func _ready() -> void:
	collision_layer = 1
	collision_mask = 6
	motion_mode = MOTION_MODE_FLOATING
	var body := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(half_width()*2,16 if role == "boss" else 10)
	body.shape = shape
	add_child(body)
	sprite = AnimatedSprite2D.new()
	has_painted_art = painted_atlas() != null
	sprite.sprite_frames = frames_for_skin()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sprite.scale = Vector2.ONE * art_scale()
	sprite.position.y = -96.0 * sprite.scale.y
	add_child(sprite)
	outline_sprite = Sprite2D.new()
	outline_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	outline_sprite.modulate = Color(0.03,0.03,0.08,0.38)
	add_child(outline_sprite)
	move_child(outline_sprite,0)
	sprite.animation = &"idle"
	refresh_sprite()
	reset_physics_interpolation()

func art_scale() -> float:
	match role:
		"boss": return 0.54
		"heavy": return 0.425
		"hero": return 0.38
	return 0.36

static func atlas_for(key: String) -> Texture2D:
	if not _atlas_cache.has(key):
		_atlas_cache[key] = load(ATLAS_PATHS.get(key, ATLAS_PATHS["guard"]))
	return _atlas_cache[key]

func painted_atlas() -> Texture2D:
	match role:
		"hero": return atlas_for("ren")
		"guard", "runner", "duelist": return atlas_for("guard")
		"ranger": return atlas_for("ranger")
		"heavy": return atlas_for("heavy")
		"boss": return atlas_for(["bronce", "sombra", "ranger", "regent"][world.stage])
	return atlas_for("guard")

func frames_for_skin() -> SpriteFrames:
	var atlas := painted_atlas()
	var index := atlas.get_rid().get_id() if atlas else -skin - 1
	if sheets.has(index):
		return sheets[index]
	# The legacy 6336×2640 sheet is only needed for skins without painted art.
	var source: Texture2D = atlas if atlas else atlas_for("guard")
	var poses: Dictionary = REN_FRAMES if role == "hero" else ENEMY_FRAMES
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	for name in poses:
		frames.add_animation(name)
		frames.set_animation_speed(name, RATES.get(name, 7))
		frames.set_animation_loop(name, name in ["walk", "sprint", "idle", "tell"])
		for frame in poses[name]:
			var region := AtlasTexture.new()
			region.atlas = source
			region.filter_clip = true
			region.region = Rect2((frame % 4) * 352, floori(frame / 4.0) * 352, 352, 352) if atlas else Rect2(frame * 264, skin * 264, 264, 264)
			if role == "hero" and frame >= 100 and frame < 200:
				var cell: int = frame-100
				region.atlas = WALK_ATLAS
				region.region = Rect2((cell%5)*343, floori(cell/5.0)*458,343,458)
			elif role == "hero" and frame >= 200:
				var cell: int = frame-200
				region.atlas = RUN_ATLAS
				region.region = Rect2((cell%4)*362, floori(cell/4.0)*362,362,362)
			elif role == "hero" and frame >= 12:
				var cell: int = frame-12
				region.atlas = MOTION
				region.region = Rect2((cell%3)*512, floori(cell/3.0)*512,512,512)
			frames.add_frame(name, region)
	sheets[index] = frames
	return frames

func sim(dt: float) -> void:
	if elevation > 10 and altitude < 1:
		position.y += world.carry_platform(position,dt)
	invulnerable = maxf(invulnerable - dt, 0)
	recovery = maxf(recovery - dt, 0)
	buffered = maxf(buffered - dt, 0)
	flash = maxf(flash - dt, 0)
	dodge_timer = maxf(dodge_timer-dt,0)
	armor_delay = maxf(armor_delay-dt,0)
	display_health = maxf(0,display_health-dt)
	clock += dt
	if role == "hero":
		if queue_time > 0:
			queue_time -= dt
			if state in ["idle","walk","jump"]:
				queue_time = 0
				world.stats["buffered_exec"] = int(world.stats.get("buffered_exec", 0)) + 1
				hero_action(queued_action)
		hero_step(dt)
	else:
		enemy_step(dt)
	if altitude > 0 or lift != 0:
		lift -= T.GRAVITY * dt
		altitude += lift * dt
		if altitude <= 0:
			altitude = 0
			lift = 0
			juggle = 0
			world.land_fx(position)
			if state == "jump":
				set_state("land")
			elif state == "dive":
				set_state("land")
			elif state == "hurt" and health > 0 and role != "hero":
				# Air hit lands into a short knockdown for readability.
				set_state("down")
				clock = 0.0
	collision_mask = 4 if altitude+elevation > 23 else 6
	velocity += push
	push = push.move_toward(Vector2.ZERO, 340 * dt)
	var previous_position := position
	move_and_slide()
	var travel_speed := previous_position.distance_to(position) / dt
	var corrected: Vector2 = world.constrain(position, role, entry > 0)
	if absf(corrected.x-position.x)>0.05 and absf(push.x)>60:
		world.particles(corrected-Vector2(0,7),Color("#d5ab8b"),5)
	if corrected.x != position.x:
		push.x = 0
	if corrected.y != position.y:
		push.y = 0
	position = corrected
	elevation = move_toward(elevation,world.height_at(position),122*dt)
	if state in ["walk","approach","retreat","flank","enter"] and travel_speed > 6.0:
		var sprinting := role == "hero" and absf(velocity.x) > T.SPEED*1.2
		var cycle_frames := 12.0 if sprinting else (10.0 if state == "walk" else 4.0)
		var cell_height := 458.0 if cycle_frames == 10.0 else (362.0 if cycle_frames == 12.0 else 352.0)
		var rendered_height := cell_height * art_scale() * (352.0 / 458.0 if cycle_frames == 10.0 else (352.0 / 362.0 if cycle_frames == 12.0 else 1.0)) * 0.49
		stride = fposmod(stride + travel_speed * dt * cycle_frames / maxf(1.0, rendered_height), cycle_frames)
	if role == "hero" or absf(position.x - world.camera_x) < 520.0 or state in ["tell","strike","hurt","down"]:
		refresh_sprite(travel_speed, dt)

func combo_reach() -> float:
	return T.COMBO_REACH[combo] + (6.0 if world.hero_style == 1 and combo == 2 else 0.0)

func contact_time() -> float:
	return T.ATTACK_HIT - (0.014 if world.hero_style == 0 else 0.0) + (0.031 if combo == 2 else 0.0)

# Drive the drawing from the same fixed clock as collision and hitstop.
func pose_index(art: StringName) -> int:
	match art:
		&"tell":
			var wind := T.BOSS_WINDUP if role == "boss" else T.ENEMY_WINDUP
			if clock < wind*0.22:
				return 0
			return 2 if chosen_action in ["ram","echo","rain"] and clock > wind*0.55 else 1
		&"hurt": return 1 if role != "hero" and clock > 0.14 else 0
		&"down":
			if role == "hero" or clock < 0.085 or altitude > 5.0:
				return 0
			return 2 if health > 0 and clock > T.KNOCKDOWN_TIME-0.095 else 1
		&"jump": return 0 if lift > 90 else (1 if lift > -130 else 2)
		&"sprint": return int(stride)%12
		&"walk": return int(stride) % sprite.sprite_frames.get_frame_count(art)
		&"idle": return int(clock*2.5) % sprite.sprite_frames.get_frame_count(art)
		&"strike",&"strike2",&"strike3":
			if role == "hero" and combo == 2 and clock > 0.25:
				return 3
			var contact := contact_time() if role == "hero" else 0.09
			var hold := 0.095 if role == "hero" else (0.18 if role == "heavy" else (0.26 if chosen_action == "ram" else 0.12))
			return 0 if not did_hit else (1 if clock < contact+hold else 2)
		&"special": return 0 if not did_hit else (1 if clock < 0.21 else (2 if clock < 0.35 else 3))
		&"cast": return 0 if not did_hit else (1 if clock < 0.135 else 2)
		&"dodge": return mini(2,int(clock*3.0/T.DODGE_TIME))
		&"land": return 0 if clock < 0.055 else 1
	return 0

func refresh_sprite(travel_speed: float = 0.0, dt: float = 0.0166667) -> void:
	var art: StringName = state
	if state == "walk" and role == "hero" and absf(velocity.x) > T.SPEED*1.2:
		art = &"sprint"
	elif state == "attack":
		art = ["strike", "strike2", "strike3"][combo]
	elif state == "strike":
		art = "strike3"
	elif state in ["approach","retreat","flank"]:
		art = "walk" if travel_speed > 6.0 else "idle"
	elif state == "enter":
		art = "jump" if altitude > 0 else ("walk" if travel_speed > 6.0 else "idle")
	if not sprite.sprite_frames.has_animation(art):
		art = "idle"
	if sprite.animation != art:
		sprite.animation = art
	var pose := pose_index(art)
	if sprite.frame != pose or last_pose != pose:
		sprite.frame = pose
		last_pose = pose
	var base_scale := art_scale()
	var pivot := 96.0
	if role == "hero":
		var frame_id: int = REN_FRAMES[art][pose]
		if frame_id >= 100 and frame_id < 200:
			base_scale *= 352.0 / 458.0 * 0.49
			pivot = 452.0
		elif frame_id >= 200:
			base_scale *= 352.0 / 362.0 * 0.49
			pivot = 356.0
		else:
			var cell: int = frame_id-12
			if cell >= 0:
				base_scale *= 0.49
				pivot = SOLES[cell]-256.0
	var juice_y := 1.0
	var juice_x := 1.0
	var lean := 0.0
	var bob := 0.0
	if state == "jump":
		juice_y = 1.09 if lift > 0 else 0.95
		juice_x = 0.95 if lift > 0 else 1.04
	elif state == "land":
		var rec := clampf(clock/0.10,0.0,1.0)
		juice_y = lerpf(0.86,1.0,rec)
		juice_x = lerpf(1.13,1.0,rec)
	elif state in ["attack","strike","special","cast"]:
		var weight := 1.4 if role == "boss" or (role == "hero" and combo == 2) else 1.0
		var drive := (1.0-smoothstep(0.0,0.10,clock-contact_time())) if role == "hero" else (1.0-smoothstep(0.09,0.24,clock))
		if not did_hit:
			drive = -0.42
		if role == "hero" and combo == 2 and state == "attack":
			# Coil low, extend through contact, settle back into guard.
			bob = 3.2*(1.0-smoothstep(0.0,contact_time(),clock)) - 2.0*sin(PI*clampf((clock-contact_time())/0.14,0,1))
			weight *= 1.25 if world.hero_style == 1 else 1.1
		lean = 4.0*weight*drive
		juice_x = 1.0+0.055*weight*drive
		juice_y = 1.0-0.035*weight*drive
	elif state == "tell":
		var anticipation := smoothstep(0.0,T.BOSS_WINDUP if role == "boss" else T.ENEMY_WINDUP,clock)
		lean = -4.0*anticipation
		juice_y = 1.0-0.07*anticipation
		if role == "heavy":
			juice_x = 1.0+0.10*anticipation
			juice_y = 1.0-0.13*anticipation
	elif state == "hurt":
		var recoil := 1.0-smoothstep(0.0,0.16,clock)
		lean = signf(push.x)*facing*5.6*recoil
		juice_y = 1.0-0.11*recoil
		juice_x = 1.0+0.07*recoil
		bob = -2.4*sin(recoil*PI)
	elif state == "down":
		var fall := smoothstep(0.0,0.16,clock)
		var settle := 1.0 - 0.22*sin(clampf((clock-0.16)/0.22,0.0,1.0)*PI)
		lean = signf(push.x if absf(push.x) > 1.0 else -facing)*6.0*fall
		juice_y = (1.0 - 0.10*fall) * settle
		bob = 1.6*fall
	elif art in [&"walk",&"sprint"]:
		if role != "hero":
			var pace := clampf(velocity.length()/220.0, 0.0, 1.4)
			bob = -absf(sin(stride*PI))*1.8*pace
			lean += sin(stride*PI)*1.2*pace + clampf(velocity.x*facing*0.012, -1.8, 1.8)
			juice_x += 0.01
			juice_y += 0.01 * absf(sin(stride*PI))
	elif art == &"idle":
		juice_y += sin(clock*4.1)*0.012
		bob += sin(clock*2.2)*0.4
		lean += sin(clock*1.7) * 0.3
	if state == "dodge":
		juice_x = 1.08
		juice_y = 0.92
		lean = 6.0
	if state in ["strike","heavy"] and not did_hit:
		juice_x = 0.96
		juice_y = 1.04
		lean = -2.5
	elif state in ["strike","heavy"] and did_hit:
		juice_x = 1.08
		juice_y = 0.96
		lean = 4.0
	if elevation > 2.0:
		juice_y = 1.0 + clampf(lift/420.0, -0.08, 0.12)
		juice_x = 1.0 - clampf(lift/700.0, -0.05, 0.08)
	elif state == "land":
		juice_y = 0.88
		juice_x = 1.14
		bob = 1.5

	var lane_scale := lerpf(0.84,1.14,clampf((position.y-158.0)/139.0,0.0,1.0))
	var ease := 1.0 - exp(-46.0*dt)
	_smooth_x = lerpf(_smooth_x, juice_x, ease)
	_smooth_y = lerpf(_smooth_y, juice_y, ease)
	_smooth_lean = lerpf(_smooth_lean, lean, 1.0 - exp(-30.0*dt))
	_smooth_bob = lerpf(_smooth_bob, bob, 1.0 - exp(-38.0*dt))
	sprite.scale = Vector2(base_scale*_smooth_x*lane_scale,base_scale*_smooth_y*lane_scale)
	sprite.position = Vector2(_smooth_lean*facing,-pivot*sprite.scale.y-altitude-elevation+_smooth_bob)

	sprite.flip_h = facing < 0
	if sprite.animation != outline_key or sprite.frame != outline_frame:
		outline_key = sprite.animation
		outline_frame = sprite.frame
		outline_sprite.texture = sprite.sprite_frames.get_frame_texture(sprite.animation,sprite.frame) if sprite.sprite_frames.has_animation(sprite.animation) else null
	outline_sprite.flip_h = sprite.flip_h
	# Project the current painted silhouette onto the ground plane.
	outline_sprite.visible = world.effective_quality > 0 or state == "dodge"
	if state == "dodge":
		outline_sprite.transform = Transform2D(0.0,sprite.scale*1.08,0.0,sprite.position-dodge_direction*8)
		outline_sprite.modulate = Color(0.22,0.55,0.61,0.42)
	else:
		var slope := 0.47 if world.stage < 2 else -0.34
		var y_axis := Vector2(slope,-0.27)*sprite.scale.y
		var base := Vector2(sprite.position.x+altitude*slope*0.4,1.0-elevation)
		outline_sprite.transform = Transform2D(Vector2(sprite.scale.x,0),y_axis,base-y_axis*pivot)
		outline_sprite.modulate = Color(0.075,0.06,0.14,0.28-minf(0.2,altitude*0.004))
	if art in [&"walk",&"sprint"]:
		if role == "hero" and sprite.frame != footmark and sprite.frame in [0,2] and velocity.length() > 35:
			world.footstep()
		footmark = sprite.frame

	var tint := Color.WHITE
	if role == "duelist":
		tint = Color(1.10,0.96,0.90)
	elif role == "ranger":
		tint = Color(0.92,1.0,1.06)
	elif role == "heavy":
		tint = Color(1.06,0.94,0.92)
	elif role == "runner":
		tint = Color(0.64,1.0,1.31)
	elif role == "boss":
		tint = [Color("#ffe4bb"),Color(0.85,1.05,1.15),Color(0.74,1.05,1.19),Color.WHITE][world.stage]
	elif role == "hero" and world.hero_style == 1:
		tint = Color(1.13,0.9,0.89)
	var stage_tint: Color = STAGE_TINT[clampi(world.stage,0,3)]
	if role != "hero":
		tint = Color(tint.r*stage_tint.r, tint.g*stage_tint.g, tint.b*stage_tint.b, tint.a)
	if reinforced:
		tint = Color(tint.r*1.16, tint.g*0.9, tint.b*0.86, tint.a)
	if state == "down":
		tint = Color(tint.r*0.8, tint.g*0.8, tint.b*0.88, tint.a)
	if flash > 0.0:
		tint = Color(2.2,1.75,1.25)
	sprite.modulate = tint
	if role == "hero" and flash <= 0 and invulnerable > 0.12 and state != "down":
		sprite.modulate.a = 0.69 + 0.31 * (0.5+0.5*cos(invulnerable*32))

	var marked := state in ["tell","special","strike","hurt"] or role in ["boss","runner","duelist"] or display_health > 0
	if marked or was_marked or shadow_height != altitude+elevation:
		queue_redraw()
	shadow_height = altitude+elevation
	was_marked = marked

func set_state(next: String) -> void:
	dive_landing = next == "land" and state == "dive"
	state = next
	clock = 0
	did_hit = false
	unique_hits.clear()

func queue_input(action: String) -> void:
	queued_action = action
	queue_time = 0.115
	world.stats["queued_inputs"] = int(world.stats.get("queued_inputs", 0)) + 1

func hero_action(action: String) -> void:
	if state == "down":
		return
	# Keep late inputs through recovery, including the last frames of a finisher.
	var late_attack := state == "attack" and clock >= T.ATTACK_TIME + (0.055 if combo == 2 else 0.0) - 0.095
	if late_attack and (action in ["jump","shuriken"] or (combo == 2 and action == "attack")):
		buffered = 0
		queue_input(action)
		return
	if (state == "land" and action != "dodge") or (state == "hurt" and clock >= 0.15) or (state == "cast" and clock >= 0.10) or (state == "dodge" and clock >= T.DODGE_TIME-0.09) or (state == "special" and clock >= 0.34 and action in ["attack","dodge","jump"]):
		queue_input(action)
		return
	if state == "hurt":
		return
	queue_time = 0.0
	if action == "dodge" and dodge_timer <= 0 and state in ["idle","walk","attack","land","jump"]:
		var move: Vector2 = world.movement_axis()
		dodge_direction = move if not move.is_zero_approx() else Vector2(facing,0)
		if absf(move.x)>0.1:
			facing = signf(move.x)
		dodge_timer = T.DODGE_COOLDOWN
		invulnerable = maxf(invulnerable,T.DODGE_TIME-0.015)
		evade_credit = true
		buffered = 0
		set_state("dodge")
		world.stats.dodges += 1
		world.sound("dodge")
		world.particles(position-Vector2(0,elevation),Color("#ad9cb3"),10)
		return
	if action == "attack":
		if state in ["jump","dive"] and (altitude > 0 or lift > 0):
			if state != "dive":
				set_state("dive")
				world.sound("dive")
		elif state == "attack" and combo < 2:
			buffered = T.COMBO_QUEUE
		elif state in ["idle","walk"]:
			combo = 0
			set_state("attack")
			world.sound("swing")
	elif action == "jump" and altitude == 0 and state in ["idle","walk"]:
		set_state("jump")
		lift = T.JUMP_SPEED
		world.sound("jump")
	elif action == "special" and altitude == 0 and state in ["idle","walk","attack"] and world.focus >= T.FOCUS_COST:
		world.focus -= T.FOCUS_COST
		world.stats.specials += 1
		buffered = 0
		invulnerable = maxf(invulnerable,0.44)
		set_state("special")
		world.sound("special")
		world.particles(position-Vector2(0,30+altitude+elevation),Color("#99dfcd"),16)
	elif action == "shuriken" and state in ["idle","walk","jump"] and world.stars>0:
		set_state("cast")

func hero_step(dt: float) -> void:
	var motion: Vector2 = world.movement_axis()
	var target := Vector2(motion.x, motion.y * T.DEPTH_SPEED) * T.SPEED * (1.14 if world.hero_style == 0 else (0.92 if world.hero_style == 1 else 1.0))
	if state in ["idle","walk","jump"]:
		if absf(motion.x) > 0.01:
			facing = signf(motion.x)
		if altitude <= 0 and lift == 0:
			var sprint: int = world.effective_run_direction()
			if sprint != 0 and sprint == signf(motion.x):
				target.x *= T.RUN_MULTIPLIER
			var next := "walk" if not motion.is_zero_approx() else "idle"
			if next != state:
				set_state(next)
	elif state == "dive":
		target = Vector2(facing * T.DIVE_SPEED, target.y * 0.65)
		if lift > -42:
			lift = move_toward(lift,-42,350*dt)
		if altitude < 44 and not did_hit:
			did_hit = world.strike(self, T.DIVE_REACH, T.DIVE_LANE, T.DIVE_DAMAGE, 79.0, "dive") > 0
	elif state == "attack":
		target *= 0.12
		if clock < T.ATTACK_HIT * 0.5 and absf(motion.x) > 0.5:
			facing = signf(motion.x)
		if combo == 2 and clock < 0.145:
			target.x += facing * 75
		var start := contact_time()
		if clock >= start and not did_hit:
			did_hit = true
			world.slash(self, combo)
		if did_hit and clock < start + 0.042:
			world.strike(self, combo_reach(), T.COMBO_LANE, (3 if world.hero_style == 1 else 2) if combo == 2 else 1, (96.0 if combo == 2 and world.hero_style == 1 else 82.0) if combo == 2 else 24.0, "finisher" if combo == 2 else "combo")
		if clock >= T.ATTACK_TIME + (0.055 if combo == 2 else 0.0):
			if buffered > 0 and combo < 2:
				combo += 1
				buffered = 0
				set_state("attack")
				world.stats["combo_chains"] = int(world.stats.get("combo_chains", 0)) + 1
				world.sound("swing")
			else:
				buffered = 0
				set_state("idle")
	elif state == "special":
		target = Vector2.ZERO
		if not did_hit and clock > 0.13:
			did_hit = true
			world.slash(self, 3)
			world.strike(self, T.SPECIAL_RADIUS, 31, 3, 100.0, "special")
		if clock > 0.43:
			set_state("idle")
	elif state == "dodge":
		target = dodge_direction*T.DODGE_SPEED
		if floori(clock/0.065) > floori((clock-dt)/0.065):
			world.dodge_trace(self)
		if clock >= T.DODGE_TIME:
			set_state("idle")
	elif state == "cast":
		target *= 0.43
		if not did_hit and clock > 0.065:
			did_hit = true
			world.throw_star(self)
		if clock > 0.19:
			set_state("jump" if altitude > 0 else "idle")
	elif state == "land":
		if dive_landing:
			target.x = facing*42.0*(1.0-minf(1.0,clock/0.10))
		if clock > (0.10 if dive_landing else 0.05):
			set_state("idle")
	elif state == "hurt":
		target = Vector2.ZERO
		if clock > 0.24:
			set_state("idle")
	elif state == "down":
		target = Vector2.ZERO
	velocity = (velocity - push).move_toward(target, T.ACCEL * dt)

func enemy_step(dt: float) -> void:
	var hero = world.hero
	var delta: Vector2 = hero.position - position
	var target := Vector2.ZERO
	if state == "down":
		if health <= 0:
			if clock > 0.45 and altitude <= 0:
				world.defeated(self)
				queue_free()
		else:
			if clock > T.KNOCKDOWN_TIME and altitude <= 0:
				invulnerable = maxf(invulnerable, 0.18)
				juggle = 0
				set_state("approach")
	elif state == "hurt":
		if clock > (0.14 if role == "boss" else 0.22):
			set_state("approach")
	elif state == "enter":
		target.x = facing * (160 if entry > 0.45 else 78)
		entry -= dt
		if entry <= 0:
			set_state("approach")
	elif state == "tell":
		var windup := T.BOSS_WINDUP if role == "boss" else T.ENEMY_WINDUP
		if chosen_action == "echo" and role == "boss" and clock >= 0.30 and not did_hit:
			did_hit = true
			world.echo_cue(self)
		if clock >= windup:
			set_state("strike")
			if role == "boss" and chosen_action == "ram":
				world.sound("hit_heavy")
			else:
				world.sound("warning" if role == "boss" else "swing")
	elif state == "strike":
		if chosen_action == "ram" and clock < 0.36:
			target.x = facing * (177 if role == "boss" else 161)
		elif role == "duelist" and clock < 0.18:
			target.x = facing * 92.0
		if clock > 0.09 and (not did_hit or (chosen_action == "ram" and clock < 0.36)):
			if not did_hit and chosen_action == "shot":
				world.fire(self)
			elif not did_hit and chosen_action == "pulse":
				world.boss_warning(self)
			elif not did_hit and chosen_action == "rain":
				world.rain_blades(self)
			elif not did_hit and chosen_action == "echo":
				world.shadow_step(self)
			elif not did_hit and chosen_action == "sweep":
				world.slash(self,3)
				world.strike(self,67 if role == "boss" else 39,29 if role == "boss" else 17,2 if role == "boss" else 1,87,"enemy_sweep")
				if role == "heavy":
					world.particles(position + Vector2(facing*24, 0), Color("#d8a06a"), 12)
					world.visuals.append({"p":position + Vector2(facing*24, -6), "life":0.22, "max":0.22, "type":"blast"})
			elif chosen_action in ["ram","melee"]:
				var ram_lane := 18.0 if (role == "boss" and chosen_action == "ram") else (16.0 if role == "boss" else 11.0)
				world.strike(self, 55 if role == "boss" else 29, ram_lane, 2 if role == "boss" else 1, 72, "enemy")
			did_hit = true
		if clock > (0.48 if role == "boss" else 0.31):
			var boss_recover := (1.18 if chosen_action == "ram" else 1.02)
			if boss_phase >= 3:
				boss_recover *= 0.82
			elif boss_phase == 2:
				boss_recover *= 0.92
			if role == "boss":
				recovery = boss_recover
			elif role == "ranger":
				recovery = 0.42
			elif role == "runner":
				recovery = 0.48
			else:
				recovery = 0.58
			set_state("retreat")
	elif state == "flank":
		# Commit to crossing, so the edge threshold cannot reverse the dodge.
		target = Vector2(retreat*approach_speed*1.35,0)
		if clock >= 1.05 or absf(delta.x) > 66:
			set_state("approach")
	elif state == "retreat":
		if absf(delta.x) < 62 and clock < 0.23:
			target.x = -facing*34
			var screen: float = position.x-world.camera_x
			if role == "boss" and (screen < 40 or screen > 600):
				target.x = 0
				target.y = 51 if position.y < 231 else -51
			else:
				target.y = retreat*27
		if clock > (0.40 if role == "boss" and chosen_action == "ram" else 0.32):
			set_state("approach")
	else:
		if absf(delta.x) > 4:
			facing = signf(delta.x)
		var ranged := role == "ranger"
		var reach := 120.0 if ranged else (68.0 if role == "runner" else (62.0 if role == "boss" else 27.0))
		var phase_boost := 1.0 + 0.10 * (boss_phase - 1) if role == "boss" else 1.0
		var speed := approach_speed * (1.32 if role in ["runner","duelist"] else (0.89 * phase_boost if role == "boss" else (0.82 if role == "heavy" else 1.0)))
		var lane := 12.0 if ranged else 13.0
		if role == "duelist" and absf(delta.x) > 44.0:
			var flank := signf(232.0-position.y) if position.y < 171 or position.y > 278 else retreat
			delta.y += flank*27
		if absf(delta.y) > lane - 4:
			target.y = signf(delta.y) * speed * 0.72
		if absf(delta.x) > reach - 4:
			target.x = signf(delta.x) * speed
		elif ranged and absf(delta.x) < 46:
			target.x = -facing * speed * 1.05
		if role == "boss" and world.stage == 0 and phase%3 == 2:
			reach = 49.0
			if absf(delta.x) > reach-4.0:
				target.x = facing*speed
		# Heavy holds ground; duelist circles; runner commits.
		if role == "heavy" and absf(delta.x) < reach + 10 and absf(delta.y) < lane + 6:
			target.x *= 0.35
		if role == "guard":
			target.x = signf(delta.x) * clampf((absf(delta.x) - reach + 4.0) * 10.0, 0.0, speed)
			target.y = signf(delta.y) * clampf((absf(delta.y) - lane + 4.0) * 9.0, 0.0, speed * 0.72)
		# A pinned archer escapes along the free lane instead of backing into the wall.
		if ranged and absf(delta.x) < 46 and (position.x-world.camera_x < 28 or position.x-world.camera_x > 612):
			if absf(delta.y) < 19.0:
				target = Vector2(0,1.0 if hero.position.y < 225 else -1.0)*speed
			else:
				# Pass the hero in the adjacent lane, then re-establish range.
				retreat = 1.0 if position.x-world.camera_x < 28 else -1.0
				set_state("flank")
				target = Vector2(retreat,0)*speed
		var shooting_space := not ranged or absf(delta.x) >= 32
		if shooting_space and absf(delta.x) <= reach and absf(delta.y) <= lane and recovery == 0 and hero.health > 0 and absf(hero.elevation-elevation) < 22 and world.can_attack(self):
			chosen_action = "shot" if ranged else "melee"
			if role == "boss":
				var pattern: Array = world.BOSS_PATTERNS[world.stage]
				chosen_action = pattern[phase % pattern.size()]
				if eclipse_phase and phase%3 == 2:
					chosen_action = "echo" if phase%2 == 0 else "rain"
				elif reinforced and phase % 4 == 3:
					chosen_action = "rain" if world.stage >= 2 else "sweep"
				# Phase 3: occasional double-pressure by shortening recovery after.
				if boss_phase >= 3 and phase % 5 == 0:
					chosen_action = "ram"
				phase += 1
			elif role == "runner":
				chosen_action = "ram"
			elif role == "duelist" and phase%2 == 1:
				chosen_action = "sweep"
			elif role == "heavy" and phase % 3 == 2:
				chosen_action = "sweep"
			if role in ["duelist","heavy"]:
				phase += 1
			set_state("tell")
			if role == "boss":
				world.sound("warning")
	if role != "boss" and state == "approach":
		var spacing: Vector2 = world.separation(self)
		if role == "guard":
			spacing.x = 0.0
		target += spacing
	if state in ["approach","idle"]:
		if role == "guard":
			target = world.steer_guard(position, target, hero.position)
		elif absf(target.x) > 2.0:
			var direction: Vector2 = world.steer(position,target)
			if absf(direction.y) == 1.0 and absf(direction.x) < 0.5:
				target = direction * maxf(35.0, target.length())
		var detour: Vector2 = world.lane_detour(position,hero.position,half_width())
		if not detour.is_zero_approx():
			target = detour*approach_speed
	velocity = (velocity - push).move_toward(target, (580 if role == "runner" else 390) * dt)

func receive(damage: int, knock: Vector2, airborne: bool = false) -> bool:
	if health <= 0 or entry > 0 or (role == "hero" and (invulnerable > 0 or (altitude > 14 and not airborne))):
		return false
	if role != "hero" and altitude > 10 and juggle >= T.JUGGLE_LIMIT:
		return false
	var guarded := role == "heavy" and state in ["approach","tell","idle"]
	var parry := role == "duelist" and state == "tell" and clock > 0.10
	if (guarded or parry) and damage == 1 and armor_delay == 0 and knock.x*facing < 0:
		armor_delay = 1.35 if parry else 1.2
		world.particles(position-Vector2(0,24),Color("#b2d6dc"),8)
		world.sound("guard")
		# Parry counter-window: duelist retaliates quickly.
		if parry:
			recovery = 0.08
		return false
	health = maxi(0, health-damage)
	queue_time = 0
	display_health = 1.1 if health > 0 and role not in ["hero","boss"] else 0.0
	if role == "boss" and not reinforced and health > 0 and health*2 <= max_health:
		reinforced = true
		boss_phase = 2
		world.particles(position-Vector2(0,32),Color("#ff9b6e"),22)
		world.sound("warning")
		world.shake = maxf(world.shake, 3.0)
	if role == "boss" and world.stage == 3 and not eclipse_phase and health > 0 and health*3 <= max_health:
		eclipse_phase = true
		boss_phase = 3
		world.particles(position-Vector2(0,32),Color("#bf8de4"),24)
		world.sound("boss")
		world.shake = maxf(world.shake, 4.0)
	push = knock
	flash = 0.105
	if role == "hero":
		invulnerable = T.HERO_INVULN
		juggle = 0
	else:
		juggle = juggle + 1 if altitude > 8 or airborne else 0
	if health <= 0:
		set_state("down")
	elif role != "boss" or state not in ["tell","strike"]:
		set_state("hurt")
		if airborne and role != "hero":
			lift = maxf(lift, 95.0)
			altitude = maxf(altitude, 6.0)
	else:
		push *= 0.30
	refresh_sprite()
	return true

# Cloth fixed to the neck, trailing the direction of movement.
func draw_sash() -> void:
	var size := sprite.scale.y / 0.36
	var anchor := Vector2(sprite.position.x-5*facing*size, -altitude-elevation-51*size)
	if state == "hurt":
		anchor.y += 5*size
	var pace := clampf(velocity.length()/135.0,0.0,1.0)
	var ink := Color("#db6441") if role == "duelist" else Color("#80c8ae")
	if role == "boss":
		ink = [Color("#e9913a"),Color("#79cfcb"),Color("#95bcff"),Color("#cd82fe")][world.stage]
	var flight: float = world.elapsed * 8.0 + position.y*0.04
	for strand in range(2 if role == "boss" else 1):
		var points := PackedVector2Array()
		var shades := PackedColorArray()
		for i in 9:
			var t := i/8.0
			var drop := (1.0-pace)*t*t*(16.0+strand*9)
			var wave := sin(flight-5.4*t+strand)*t*5.0
			var p := anchor+Vector2(-facing*t*(28+pace*18+strand*9),drop+wave-pace*t*7)*size
			var w := (3.4-2.8*t)*size
			points.append(p-Vector2(0,w))
			points.insert(0,p+Vector2(0,w))
			shades.append(ink.lightened(0.18*t))
			shades.insert(0,ink.darkened(0.5))
		draw_polygon(points,shades)

func _draw() -> void:
	if role in ["duelist","runner","boss"] and state != "down" and world.effective_quality > 0:
		draw_sash()
	var contact := 1.0 - minf((altitude+elevation) * 0.009, 0.62)
	var width := (34.0 if role == "boss" else (24.0 if role == "heavy" else 19.0)) * contact
	var shadow_y := -2-elevation
	if world.effective_quality == 0:
		draw_rect(Rect2(-width,shadow_y,width*2,4),Color(0.04,0.035,0.09,0.42*contact))
	else:
		draw_texture_rect(world.scenery.soft,Rect2(-width*1.6,shadow_y-3,width*3.2,12),false,Color(0.04,0.035,0.09,0.62*contact))
		if role == "boss":
			draw_texture_rect(world.scenery.soft,Rect2(-width*2.1,shadow_y-5,width*4.2,16),false,Color(0.1,0.05,0.12,0.18*contact))
	if world.effective_quality > 0 and role in ["ranger","heavy","runner"]:
		var ring_col := Color("#8fd8e8") if role == "ranger" else (Color("#ffb07a") if role == "heavy" else Color("#c8f08a"))
		var rr := 21.0 if role == "heavy" else 17.0
		draw_set_transform(Vector2(0,2-elevation),0,Vector2(1,0.42))
		draw_arc(Vector2.ZERO, rr, 0, TAU, 18, Color(ring_col, 0.14 + 0.05*sin(clock*5.0)), 1.2)
		draw_set_transform(Vector2.ZERO)
	if state == "hurt" and push.length() > 40.0:
		var smear := push.normalized()*minf(22.0, push.length()*0.12)
		draw_line(Vector2(0,-elevation-24), Vector2(0,-elevation-24)-smear, Color(1.0,0.82,0.68,0.28), 3.0, true)
	if state == "strike" and role == "boss" and chosen_action == "sweep":
		var sweep_t := clampf(clock/0.31, 0.0, 1.0)
		var sweep_col := Color("#ffd29b") if not eclipse_phase else Color("#c9a0f0")
		var a0 := -facing*1.05 + facing*sweep_t*2.1
		draw_arc(Vector2(0,-28), 40.0 + sweep_t*18.0, minf(a0, a0+facing*1.2), maxf(a0, a0+facing*1.2), 16, Color(sweep_col, 0.42*(1.0-sweep_t*0.5)), 3.0, true)
		draw_arc(Vector2(0,-28), 46.0 + sweep_t*22.0, minf(a0, a0+facing*0.7), maxf(a0, a0+facing*0.7), 12, Color("#fff0ce", 0.28*(1.0-sweep_t)), 1.5, true)
	if role == "runner" and state in ["strike","retreat"] and absf(velocity.x) > 60:
		for k in range(3):
			draw_line(Vector2(-facing*(14+k*12), -6-k*9), Vector2(-facing*(26+k*15), -6-k*9), Color(0.78,0.94,0.6,0.22-k*0.05), 1.5)
	if display_health > 0:
		var y := -elevation-altitude-76.0*art_scale()/0.36
		var opacity := minf(1,display_health*5.0)
		draw_rect(Rect2(-13,y,26,4),Color(0.06,0.06,0.1,opacity))
		draw_rect(Rect2(-12,y+1,24.0*health/max_health,2),Color(Color("#ff9a72"),opacity))
	if role == "boss":
		var aura := Color("#bf8de4") if eclipse_phase else (Color("#ff9b6e") if reinforced else Color("#ffd29b"))
		var q: int = world.effective_quality
		var center := Vector2(0,-altitude-elevation-52)
		if q > 0 and state != "down":
			draw_texture_rect(world.scenery.soft,Rect2(center-Vector2(65,65),Vector2(130,130)),false,Color(aura,0.35))
			var radius := 41.0 + sin(world.elapsed*3.0)*2.0
			var count: int = 3 + world.stage
			for i in count:
				var a: float = TAU*i/count + world.elapsed*0.38*boss_phase
				draw_arc(center,radius,a,a+TAU*0.74/count,12,Color(aura,0.62),1.0,true)
				var point := center + Vector2.from_angle(a)*radius
				draw_line(point-Vector2.from_angle(a)*3,point+Vector2.from_angle(a)*3,aura,1.6,true)
	if state == "tell":
		var t := clampf(clock/(T.BOSS_WINDUP if role == "boss" else T.ENEMY_WINDUP),0,1)
		var tell_col := Color(1,0.51,0.27)
		if chosen_action == "rain":
			tell_col = Color(0.62,0.85,1.0)
		elif chosen_action == "echo":
			tell_col = Color(0.89,0.65,0.96)
		elif chosen_action == "ram":
			tell_col = Color(1.0,0.32,0.24)
		elif chosen_action == "shot":
			tell_col = Color(1.0,0.80,0.45)
		if role == "heavy" and chosen_action == "melee":
			var tip := Vector2(29*facing,-elevation)
			var step := Vector2(7*facing,0)
			draw_line(Vector2.ZERO,tip,Color(tell_col,0.4+t*0.5),2,true)
			draw_polyline(PackedVector2Array([tip-step+Vector2(0,-4),tip,tip-step+Vector2(0,4)]),Color("#fff1be"),2,true)
		if chosen_action == "sweep":
			var reach := Vector2(67,29) if role == "boss" else Vector2(39,17)
			draw_set_transform(Vector2.ZERO,0,Vector2(1,reach.y/reach.x))
			draw_circle(Vector2.ZERO,reach.x,Color(tell_col,0.08+0.08*t))
			draw_arc(Vector2.ZERO,reach.x,-PI/2,TAU*t-PI/2,36,Color(tell_col,0.8),2.0,true)
			draw_set_transform(Vector2.ZERO)
		elif chosen_action == "shot" and role == "boss":
			for dy in [-37,0,37]:
				var start := Vector2(facing*17,-18-elevation)
				var aim := clampf(world.hero.position.y-position.y,-24,24)*0.62
				draw_line(start,start+Vector2(158*facing,dy+aim)*0.77,Color(tell_col,0.18+0.54*t),1.2,true)
		var cue_y := -elevation-87.0*art_scale()/0.36
		draw_arc(Vector2(0,cue_y),8,-PI*0.5,TAU*t-PI*0.5,20,tell_col,2.0,true)
		draw_rect(Rect2(-1,cue_y-5,2,6),tell_col)
		draw_rect(Rect2(-1,cue_y+2,2,2),tell_col)
		if role == "boss":
			draw_arc(Vector2(0,-elevation), 28+8*t, 0, TAU, 24, Color(tell_col,0.18+0.12*t), 2.0)
		if chosen_action == "shot" and role != "boss":
			draw_line(Vector2(facing*10,-14),Vector2(facing*51,-14),Color(0.98,0.64,0.51,t*0.52),1)
			draw_circle(Vector2(facing*11,-14),2,Color("#fff1be"))
		if chosen_action == "ram" and role == "runner":
			var trail := Vector2(11*facing,2)
			draw_line(trail,trail+Vector2(31*facing,0),Color(1,0.57,0.34,0.45+t*0.3),2)
		if role == "boss":
			var cue := Color("#ffad74") if chosen_action == "ram" else (Color("#9be6a8") if chosen_action == "echo" else (Color("#ffbf7a") if chosen_action == "pulse" else (Color("#ffd36a") if chosen_action == "rain" else Color("#bde1b2"))))
			if chosen_action == "pulse":
				draw_arc(Vector2(0,-22),18+20*t,0,TAU,22,Color("#ffbf7a",0.28+t*0.32),2)
			elif chosen_action == "echo":
				draw_arc(Vector2(0,-22),16+16*t,0,TAU,22,Color("#9be6a8",0.30+t*0.34),2)
			elif chosen_action == "ram":
				var ram_len := 62.0 + 24.0 * t
				draw_line(Vector2(facing*10,-18),Vector2(facing*ram_len,-18),Color("#ff8a6a",0.28+t*0.5),4)
				draw_line(Vector2(facing*10,-2),Vector2(facing*ram_len,-2),Color("#ff5a45",0.10+t*0.18),2)
				draw_circle(Vector2(facing*ram_len,-18),3.0+2.0*t,Color(1.0,0.72,0.58,0.25+t*0.35))
				draw_rect(Rect2(minf(facing*10.0,facing*ram_len), -5.0, absf(ram_len-10.0), 4.0), Color(0.9,0.28,0.2,0.05+t*0.08))
			elif chosen_action == "rain":
				for n in range(3):
					draw_line(Vector2(-18+n*18,-70+t*10),Vector2(-14+n*18,-52+t*10),Color("#ffd36a",0.25+t*0.35),2)
			for n in range(3):
				var offset := Vector2(facing*(22+n*7),-3)
				draw_polyline(PackedVector2Array([offset+Vector2(0,-3),offset+Vector2(4*facing,0),offset+Vector2(0,3)]),Color(cue,0.48+t*0.46),1)
	elif state == "special":
		var spec_frac := clampf(clock/0.43,0.0,1.0)
		draw_arc(Vector2(0,-24),20+26*spec_frac,0,TAU,26,Color(0.6,0.9,0.8,(1.0-spec_frac)*0.8),2)
	elif state == "strike" and chosen_action == "ram":
		var ram_t := clampf(clock / 0.36, 0.0, 1.0)
		var back := -facing * (18.0 + 28.0 * ram_t)
		draw_line(Vector2(back, -10.0), Vector2(back - facing * 28.0, -10.0), Color(1.0, 0.58, 0.38, 0.28 * (1.0 - ram_t * 0.4)), 3.0)
		draw_line(Vector2(back + facing * 6.0, -4.0), Vector2(back - facing * 18.0, -4.0), Color(1.0, 0.82, 0.62, 0.18), 2.0)
		draw_circle(Vector2(-facing * 8.0, -2.0), 8.0 + 5.0 * (1.0 - absf(ram_t - 0.5) * 2.0), Color(0.95, 0.35, 0.24, 0.10))
	elif role == "boss" and state == "retreat":
		draw_arc(Vector2.ZERO,17,0.0,TAU,18,Color("#a8e4c8"),1)
