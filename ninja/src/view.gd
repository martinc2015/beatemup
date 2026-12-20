extends Node2D

const T = preload("res://src/tuning.gd")
const COVER = preload("res://assets/scenery/eclipse_cover.webp")
const PORTRAIT = preload("res://assets/scenery/ren_portrait.png")
const CRATE = preload("res://assets/scenery/salt_crate.png")
const TALL_CRATE = preload("res://assets/scenery/salt_tall.png")
const DEBRIS = preload("res://assets/scenery/salt_debris.png")
const WALKWAY = preload("res://assets/scenery/salt_walkway.png")
const PROP_TONES := [Color.WHITE, Color("#dfebcf"), Color("#aebbe0"), Color("#e4d3ba")]
const VIGNETTE = preload("res://assets/vignette.png")
const SECTOR_ART_PATHS := [
	["res://assets/scenery/coast_panorama.webp", "res://assets/scenery/coast_floor.webp", "res://assets/scenery/coast_preview.webp", 1110.0],
	["res://assets/scenery/forest_panorama.webp", "res://assets/scenery/forest_floor.webp", "res://assets/scenery/forest_preview.webp", 1060.0],
	["res://assets/scenery/storm_panorama.webp", "res://assets/scenery/storm_floor.webp", "res://assets/scenery/storm_preview.webp", 940.0],
	["res://assets/scenery/sanctuary_panorama.webp", "res://assets/scenery/sanctuary_floor.webp", "res://assets/scenery/sanctuary_preview.webp", 880.0],
]
static var _previews: Dictionary = {}
static var _sector_art_cache: Dictionary = {}
const CONTROL_ROWS := [
	["Moverse y cambiar de carril", "Flechas o WASD"],
	["Correr", "Doble toque y sostené Izq./Der. o A/D"],
	["Atacar y encadenar golpes", "Z / J / 0 numérico"],
	["Saltar", "X / K / punto normal o numérico"],
	["Atacar en el aire", "Ataque durante un salto"],
	["Esquivar", "V / Shift / 1 numérico"],
	["Lanzar shuriken", "Enter normal o numérico / F / U"],
	["Usar técnica con concentración", "C / L / 3 numérico"],
	["Recoger un objeto cercano", "E"],
	["Iniciar, reanudar o continuar", "Espacio / Enter normal o numérico"],
	["Pausar o reanudar", "Espacio / Esc / P"],
	["Reiniciar desde pausa o resultados", "R"],
	["Cambiar FPS / pantalla / audio", "F10 / F11 / M"],
	["Navegar el menú y la pausa", "Tab o flechas · Enter para elegir"],
]
const MOBILE_CONTROL_ROWS := [
	["Moverse / cambiar de carril", "Joystick izquierdo"],
	["Correr", "Doble toque lateral y sostené"],
	["Atacar con katana", "B · también en el aire"],
	["Saltar", "A"],
	["Esquivar", "Y"],
	["Lanzar shuriken", "X"],
	["Usar técnica", "Botón TÉCNICA"],
	["Levantar un objeto", "RECOGER cuando aparece"],
	["Pausar", "Botón superior derecho"],
]
const MOBILE_ZOOM_PIVOT := Vector2(320, 307)
const STAGE_TINTS := [Vector3(1.02,0.95,0.88), Vector3(0.86,1.02,0.90), Vector3(0.84,0.90,1.08), Vector3(0.98,0.86,1.06)]
const GRADE_TINTS := [Color(0.98,0.80,0.72,0.055),Color(0.72,0.96,0.86,0.055),Color(0.70,0.80,1.0,0.065),Color(0.86,0.72,1.0,0.06)]
const NIGHT = Color("#151724")
const INK = Color("#181629")
const PAPER = Color("#fff0ce")
const MINT = Color("#99dfcd")
const WARM = Color("#f6a66c")
const SOFT = Color("#a9abbc")
const TEAL = Color("#b16c68")

var game
var background := false
var display := SystemFont.new()
var small := SystemFont.new()
var buttons: Dictionary = {}
var button_mode := ""
var menu_focus := -1
var width_cache: Dictionary = {}
var grade_rect: ColorRect
var pointer := Vector2(-100,-100)
var mobile_zoom := 1.0
var mobile_world_camera: Camera2D
var mobile_window: JavaScriptObject
var portrait_dock := false
var portrait_top := 0.0
var portrait_height := 360.0
var portrait_scale_y := 1.0
var rain := PackedVector2Array()
var _last_tint := Vector3.ZERO
var _last_pulse := -1.0
var _last_scan := -1.0
var _shown_score := -1
var _score_pulse := 0.0
var _shown_hp := -1
var _hurt_flash := 0.0
var trailing_hp := 10.0
var damage_hold := 0.0

static func sector_art(index: int) -> Array:
	var key := clampi(index, 0, SECTOR_ART_PATHS.size() - 1)
	if not _sector_art_cache.has(key):
		var paths: Array = SECTOR_ART_PATHS[key]
		_sector_art_cache[key] = [load(paths[0]), load(paths[1]), null, paths[3]]
	return _sector_art_cache[key]

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	display.font_names = PackedStringArray(["Bahnschrift","Segoe UI"])
	display.font_weight = 750
	small.font_names = PackedStringArray(["Consolas","Courier New"])
	small.font_weight = 700
	if background:
		set_process_input(false)
		if game.mobile_mode:
			mobile_world_camera = game.get_node("Camara") as Camera2D
			if OS.has_feature("web"):
				mobile_window = JavaScriptBridge.get_interface("window")
		else:
			set_process(false)
	else:
		grade_rect = ColorRect.new()
		grade_rect.position = Vector2.ZERO
		grade_rect.size = Vector2(640,360)
		grade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var grade_mat := ShaderMaterial.new()
		grade_mat.shader = preload("res://assets/grade.gdshader")
		grade_rect.material = grade_mat
		grade_mat.set_shader_parameter("vignette_strength",0.9)
		grade_mat.set_shader_parameter("grain_amount",0.03)
		add_child(grade_rect)

func _process(delta: float) -> void:
	if not background and game.mode == "play":
		_score_pulse = maxf(0.0,_score_pulse-delta*6)
		_hurt_flash = maxf(0.0,_hurt_flash-delta*8)
		damage_hold = maxf(0,damage_hold-delta)
		if game.hero.health > trailing_hp or game.stage_intro > 0.7:
			trailing_hp = game.hero.health
		elif damage_hold <= 0.0:
			trailing_hp = move_toward(trailing_hp,game.hero.health,delta*5)
	# Mobile only: zoom on the arena, never the menus, HUD, touch controls or collision space.
	if mobile_world_camera == null or not is_instance_valid(game.hero):
		return
	var phone_portrait: bool
	if mobile_window != null:
		phone_portrait = float(mobile_window.innerHeight) > float(mobile_window.innerWidth)
	else:
		var screen := DisplayServer.window_get_size()
		phone_portrait = screen.y > screen.x
	var stretch := Window.CONTENT_SCALE_ASPECT_EXPAND if phone_portrait else Window.CONTENT_SCALE_ASPECT_KEEP
	if get_window().content_scale_aspect != stretch:
		get_window().content_scale_aspect = stretch
	var room := get_viewport_rect().size
	var dock := phone_portrait and room.y >= 660.0
	# Use the spare vertical height; keep the entire horizontal arena and a dedicated touch area.
	var height := clampf(room.y - 298.0, 360.0, 420.0) if dock else 360.0
	var stretch_y := height / 360.0
	var top := floorf(maxf(0.0, room.y - height - 289.0) * 0.5) if dock else 0.0
	if portrait_dock != dock or portrait_top != top or portrait_height != room.y or portrait_scale_y != stretch_y:
		portrait_dock = dock
		portrait_top = top
		portrait_height = room.y
		portrait_scale_y = stretch_y
		game.view.position = Vector2(0.0, top)
		game.view.scale = Vector2(1.0, stretch_y)
		game.view.portrait_scale_y = stretch_y
		game.view.portrait_dock = dock
		game.view.portrait_top = top
		game.view.portrait_height = room.y
		if is_instance_valid(game.mobile_controls):
			game.mobile_controls.set_portrait_dock(top if dock else -1.0, height)
	var space: float = game.hero.position.x - game.camera_x
	var margin := minf(space, 640.0 - space)
	for enemy in game.enemies:
		if is_instance_valid(enemy) and enemy.health > 0:
			var x: float = enemy.position.x - game.camera_x
			margin = minf(margin, minf(x, 640.0 - x))
	# Unzoom near the edges so off-screen arrivals and arena boundaries stay legible.
	var goal := 1.0 + 0.14 * smoothstep(26.0, 86.0, margin)
	if game.mode in ["title", "sectors", "controls", "options"]:
		goal = 1.0
	mobile_zoom = lerpf(mobile_zoom, goal, 1.0 - exp(-11.0 * delta))
	var scale2 := Vector2(mobile_zoom, mobile_zoom * stretch_y)
	mobile_world_camera.zoom = scale2
	mobile_world_camera.offset = (MOBILE_ZOOM_PIVOT - Vector2(320, 180)) * (1.0 - 1.0 / mobile_zoom)
	if dock:
		mobile_world_camera.offset.y += (room.y * 0.5 - height * 0.5 - top) / scale2.y
	(get_parent() as CanvasLayer).transform = Transform2D(0.0, scale2, 0.0,
		MOBILE_ZOOM_PIVOT * (1.0 - mobile_zoom) * Vector2(1.0, stretch_y) + Vector2(0.0, top))

func _input(event: InputEvent) -> void:
	if background:
		return
	if event is InputEventMouseMotion:
		pointer = make_input_local(event).position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		pointer = make_input_local(event).position
		for box in buttons:
			if box.has_point(pointer):
				menu_focus = -1
				buttons[box].call()
				get_viewport().set_input_as_handled()
				return

func handle_menu_key(event: InputEventKey) -> bool:
	if game.mode != button_mode or buttons.is_empty():
		return false
	var key := event.physical_keycode
	var direction := 0
	match key:
		KEY_TAB: direction = -1 if event.shift_pressed else 1
		KEY_LEFT, KEY_UP: direction = -1
		KEY_RIGHT, KEY_DOWN: direction = 1
	if direction != 0:
		if menu_focus < 0:
			menu_focus = 0 if direction > 0 else buttons.size() - 1
		else:
			menu_focus = posmod(menu_focus + direction, buttons.size())
		return true
	if key in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and menu_focus >= 0 and menu_focus < buttons.size():
		var action: Callable = buttons.values()[menu_focus]
		menu_focus = -1
		action.call()
		return true
	return false

func _draw() -> void:
	if background:
		draw_scene()
		return
	if grade_rect and grade_rect.material is ShaderMaterial and game.effective_quality > 0:
		var mat := grade_rect.material as ShaderMaterial
		var tint_v: Vector3 = STAGE_TINTS[clampi(game.stage,0,3)]
		var pulse := 0.0
		if game.mode == "play" and game.hero and game.hero.health <= 3:
			pulse = 0.35 + 0.15 * sin(game.combat_clock*6.0)
		for enemy in game.enemies:
			if enemy.role == "boss" and enemy.health > 0:
				pulse = maxf(pulse, 0.12 + 0.06 * (enemy.boss_phase - 1))
		if tint_v != _last_tint:
			mat.set_shader_parameter("tint", tint_v); _last_tint = tint_v
		if absf(pulse - _last_pulse) > 0.01:
			mat.set_shader_parameter("pulse", pulse); _last_pulse = pulse
		var scan := 0.08 if game.effective_quality == 2 else 0.02
		if scan != _last_scan:
			mat.set_shader_parameter("scanline", scan); _last_scan = scan
	if button_mode != game.mode:
		button_mode = game.mode
		menu_focus = -1
	buttons.clear()
	if portrait_dock:
		# Letterbox belongs to the mobile presentation, not the combat world.
		var offset := portrait_top / portrait_scale_y
		block(0, -offset, 640, offset, Color("#091420"))
		block(0, 360, 640, (portrait_height - portrait_top) / portrait_scale_y - 360.0, Color("#091420"))
		block(0, 360, 640, 2, Color("#405568"))
	if grade_rect != null and not background:
		grade_rect.visible = game.effective_quality == 2
	if game.mode == "title":
		draw_title()
		return
	if game.mode == "sectors":
		draw_sectors()
		return
	if game.mode == "options":
		draw_options()
		return
	if game.mode == "controls":
		draw_controls()
		return
	if game.mobile_mode:
		var zoom: float = game.panorama.mobile_zoom
		draw_set_transform(MOBILE_ZOOM_PIVOT * (1.0 - zoom), 0.0, Vector2.ONE * zoom)
	draw_world_fx()
	if game.mobile_mode:
		draw_set_transform(Vector2.ZERO)
	if game.effective_quality > 0:
		draw_texture(VIGNETTE,Vector2.ZERO,Color(1,1,1,0.32 if game.effective_quality == 1 else 0.38))
	# grano de textura retirado: lo provee el shader de grado (iteracion 99)
	if game.mode == "play" and game.hero.health <= 3 and game.hero.health > 0 and game.effective_quality > 0:
		var low_pulse := 0.10+0.08*sin(game.combat_clock*6.0)
		block(0,44,640,3,Color(1.0,0.25,0.2,low_pulse))
		block(0,313,640,3,Color(1.0,0.25,0.2,low_pulse))
		block(0,44,3,272,Color(1.0,0.25,0.2,low_pulse))
		block(637,44,3,272,Color(1.0,0.25,0.2,low_pulse))
	block(0,0,640,316,GRADE_TINTS[game.stage])
	if game.stage == 2 and game.mode == "play":
		var flash_wave := sin(game.combat_clock*3.7)*sin(game.combat_clock*9.1+1.3)
		if flash_wave > 0.94:
			block(0,0,640,316,Color(0.85,0.9,1.0,(flash_wave-0.94)*2.2))
	if game.mode == "play" and game.effective_quality > 0:
		for enemy in game.enemies:
			if enemy.role == "boss" and enemy.health > 0 and enemy.eclipse_phase:
				block(0,0,640,316,Color(0.35,0.18,0.55,0.04 + 0.02*sin(game.combat_clock*5.0)))
				break
			elif enemy.role == "boss" and enemy.health > 0 and enemy.reinforced:
				block(0,0,640,316,Color(0.55,0.18,0.10,0.03 + 0.015*sin(game.combat_clock*4.0)))
				break
	if game.freeze > 0.04:
		block(0,0,640,316,Color(1,0.9,0.72,(game.freeze-0.04)*2.2))
	if game.mode in ["play","clear"]:
		draw_foreground(game.render_origin.x)
	if game.mode == "play" and game.hero:
		if _shown_hp >= 0 and game.hero.health < _shown_hp:
			_hurt_flash = 1.0
			damage_hold = 0.32
		_shown_hp = game.hero.health
		if _hurt_flash > 0.02 and game.effective_quality > 0:
			var hf: float = _hurt_flash
			block(0,0,640,7,Color(1.0,0.28,0.24,0.35*hf))
			block(0,309,640,7,Color(1.0,0.28,0.24,0.35*hf))
			block(0,0,6,316,Color(1.0,0.28,0.24,0.30*hf))
			block(634,0,6,316,Color(1.0,0.28,0.24,0.30*hf))
	if game.stage_intro > 0.0 and game.mode in ["play","clear"]:
		var p: float = clampf(game.stage_intro/0.9, 0.0, 1.0)
		var edge := smoothstep(0.0, 0.55, p)
		var band := 26.0 * edge
		block(0,0,640,band,Color(0.02,0.03,0.06,0.82))
		block(0,316-band,640,band,Color(0.02,0.03,0.06,0.82))
		block(0,band,640,1,Color(MINT,0.35*edge))
		block(0,316-band-1,640,1,Color(MINT,0.35*edge))
		if p > 0.25:
			var fade_a: float = smoothstep(0.25,0.55,p) * smoothstep(0.0,0.5,p)
			var span := 165*fade_a
			draw_texture_rect(game.scenery.soft, Rect2(70,80,500,144),false,Color(INK,fade_a))
			block(320-span,181,span*2,1,Color(WARM,fade_a))
			center("SECTOR %02d" % (game.stage+1), 320, 148, 10, Color(MINT, fade_a), true)
			center(game.NAMES[game.stage], 320, 170, 22, Color(PAPER, fade_a), true)
	draw_hud()
	if game.mode == "play":
		draw_prompts()
		if game.rate_banner > 0:
			block(520,34,110,21,Color("#13263ae8"))
			center("LIMITE %d FPS" % game.fps_limit,575,48,10,MINT)
		if game.auto_notice > 0 and game.quality == 3:
			block(10,10,119,20,Color("#13263ae0"))
			center("AUTO: %s" % ["BAJO","MEDIO","ALTO"][game.effective_quality],69,24,9,WARM)
	if game.fade > 0.01:
		var iris := smoothstep(0.0,1.0,game.fade)
		block(0,0,640,360,Color(0.03,0.04,0.09,iris*0.65))
		block(0,0,640,180*iris,NIGHT)
		block(0,360-180*iris,640,180*iris,NIGHT)
	match game.mode:
		"pause": draw_dialog("PARTIDA EN PAUSA","","Reanudar",game.pause)
		"over": draw_dialog("FIN DE LA PARTIDA","PUNTOS  %08d" % game.score,"Volver a jugar",game.begin)
		"clear": draw_dialog("SECTOR LIBERADO","%s   /   %02d s   /   +%d" % [game.NAMES[game.stage],int(game.sector_time),game.clear_bonus],"Continuar",game.next_stage)
		"win": draw_dialog("EL ECLIPSE TERMINÓ","PUNTOS  %08d   /   RÉCORD  %08d" % [game.score,game.best],"Nueva partida",game.begin)

func text(value: String, pos: Vector2, size: int=12, color: Color=PAPER, strong: bool=false) -> void:
	draw_string(display if strong else small,pos,value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func center(value: String, x: float, y: float, size: int, color: Color=PAPER, strong: bool=false) -> void:
	var face := display if strong else small
	var key := "%d|%s|%s" % [size, "fuerte" if strong else "chica", value]
	if not width_cache.has(key):
		width_cache[key] = face.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var width: float = float(width_cache[key])
	text(value,Vector2(roundf(x-width/2),y),size,color,strong)

func block(x: float, y: float, w: float, h: float, col: Color) -> void:
	draw_rect(Rect2(x,y,w,h),col)

func outline(x: float,y: float,w: float,h: float,col: Color) -> void:
	draw_rect(Rect2(x,y,w,h),col,false)

func button(box: Rect2, title: String, action: Callable, primary: bool=false) -> void:
	var focused := menu_focus == buttons.size()
	var hot := box.has_point(pointer) or focused
	var color := (MINT if hot else WARM) if primary else (Color("#344954") if hot else Color("#203440"))
	draw_rect(box.grow(2),Color("#0d1423"))
	draw_rect(box,color)
	if focused:
		draw_rect(box.grow(2), MINT, false, 2.0)
	draw_rect(box,MINT if hot else (Color("#ffda9a") if primary else Color("#536b79")),false)
	block(box.position.x,box.end.y-2,box.size.x,2,Color(INK,0.25))
	if primary:
		block(box.position.x+2,box.position.y+1,box.size.x-4,1,Color(PAPER,0.42))
	if primary and box.size.x > 190:
		var tip := Vector2(box.end.x-19,box.get_center().y)
		for i in 2:
			draw_polyline(PackedVector2Array([tip+Vector2(-4,-5),tip,tip+Vector2(-4,5)]),INK,1.8,true)
			tip.x += 5
	center(title,box.get_center().x,box.get_center().y+4,13,INK if primary else PAPER,true)
	buttons[box] = action

func draw_scene() -> void:
	var camera: float = game.render_origin.x
	draw_set_transform(Vector2(0,-game.render_origin.y))
	if game.effective_quality > 0:
		draw_atmosphere(camera)
	for spec in game.Routes.PLATFORMS[game.stage]:
		draw_deck(game.Routes.deck(spec,game.route_clock),float(spec[4]),camera,bool(spec[5]))
	for prop in game.props:
		draw_prop(prop,camera)
	for spec in game.Routes.TRAPS[game.stage]:
		var x: float = spec[0]-camera
		if x > -25 and x < 660:
			var y: float = spec[1]
			block(x-14,y-6,28,12,Color("#24293b"))
			outline(x-13,y-5,26,10,Color("#8e6970"))
			for i in range(5):
				block(x-10+i*5,y-2,2,5,Color("#b48173"))
	for kit in game.loot:
		draw_pickup(kit, camera)


var canopies: Dictionary = {}

# One retained triangle mesh per biome. Sway moves the branch as a whole.
func build_canopy(stage: int) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var vertices := PackedVector2Array()
	var shades := PackedColorArray()
	var ink := Color("#101c24d9") if stage == 1 else Color("#17212ace")
	for i in 3:
		var tip := Vector2(36+i*34,86-i*32)
		var root := Vector2(-16,-10)
		var curve := Vector2(16+i*28,-3)
		var last := root
		for j in 7:
			var u := (j+1)/7.0
			var p := root.bezier_interpolate(curve,curve,tip,u)
			var w := (p-last).normalized().orthogonal()*(1.8-u*1.5)
			var blade := Vector2(-8+j*2+stage*10,14+4*sin(i+j)+i*2)*(1.2-u*0.68)
			var edge := p+blade*0.5+Vector2(-4,1)
			var rim := p+blade*0.52+Vector2(3,-2)
			vertices.append_array(PackedVector2Array([last-w,last+w,p+w,last-w,p+w,p-w,
				p,edge,p+blade,p,p+blade,rim]))
			for k in 12:
				shades.append(ink.lightened(0.12) if k >= 9 else ink)
			last = p
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = shades
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func draw_foreground(camera: float) -> void:
	# Edge-anchored foreground occluders: real parallax depth without hiding the arena.
	if game.effective_quality <= 0:
		return
	var t: float = game.combat_clock
	var sway: float = sin(t*0.9)
	draw_set_transform(Vector2(0,-game.render_origin.y))
	# Frame only the canopy. Continuous travel avoids the old 52 px wrap jump.
	for side in [1.0,-1.0]:
		var x: float = (0.0 if side > 0 else 640.0) + side*9*sin(camera*0.008)
		draw_set_transform(Vector2(x, -game.render_origin.y),sway*0.018,Vector2(side,1))
		if game.stage < 2:
			if not canopies.has(game.stage):
				canopies[game.stage] = build_canopy(game.stage)
			draw_mesh(canopies[game.stage],null,Transform2D.IDENTITY,Color.WHITE)
		else:
			var ink := Color("#121528ed")
			draw_colored_polygon(PackedVector2Array([Vector2(-14,-10),Vector2(133,-10),Vector2(70,9),Vector2(-14,19)]),ink)
			for i in 3:
				var at := Vector2(14+24*i,14-3*i)
				var end := at+Vector2(sway*2,18+9*(2-i))
				draw_line(at,end,ink,1.6,true)
				if game.stage == 2:
					draw_circle(end,3,Color("#a7ccdc"))
					draw_line(end,end+Vector2(0,12),Color("#7994c2"),1.0)
				else:
					draw_colored_polygon(PackedVector2Array([end+Vector2(-4,-6),end+Vector2(4,-6),end+Vector2(4+sway*3,13),end+Vector2(-4+sway*3,13)]),Color("#e6ceabda"))
					draw_line(end,end+Vector2(sway,8),Color("#aa4237"),2)
	draw_set_transform(Vector2.ZERO)

func draw_pickup(kit: Dictionary, camera: float) -> void:
	var p: Vector2 = kit.p-Vector2(camera,0)
	if p.x < -35 or p.x > 675:
		return
	var y: float = p.y-9-game.height_at(kit.p)-sin(kit.clock*4.5)*3.0
	var kind: String = kit.get("kind","heal")
	var tone := MINT if kind == "heal" else (WARM if kind == "relic" else PAPER)
	block(p.x-8,p.y-game.height_at(kit.p)-2,16,3,Color("#24233473"))
	draw_circle(Vector2(p.x,y-4),13,Color(tone,0.17))
	if game.effective_quality > 0:
		var hk: float = game.height_at(kit.p)
		draw_set_transform(Vector2(p.x, p.y - hk + 2.0), 0.0, Vector2(1.0, 0.42))
		draw_arc(Vector2.ZERO, 13.0 + 2.0*sin(kit.clock*3.0), 0, TAU, 18, Color(tone, 0.34), 1.4)
		draw_set_transform(Vector2.ZERO)
		for i in range(2):
			var a: float = kit.clock*2.4 + i*PI
			draw_circle(Vector2(p.x + cos(a)*11.0, y - 4.0 + sin(a)*4.0), 1.4, Color(tone, 0.65))
	if kind == "relic":
		if game.hero.elevation < 9 and absf(game.hero.position.x-kit.p.x) < 152:
			var route_mark := p-Vector2(37,14)
			draw_line(route_mark,route_mark+Vector2(7,-5),Color(WARM,.75),2)
			draw_line(route_mark+Vector2(7,-5),route_mark+Vector2(13,0),Color(WARM,.75),2)
		var center_point := Vector2(p.x,y-6)
		draw_colored_polygon(PackedVector2Array([center_point+Vector2(0,-8),center_point+Vector2(7,0),center_point+Vector2(0,8),center_point+Vector2(-7,0)]),tone)
		draw_line(center_point+Vector2(-4,0), center_point+Vector2(2,-5), PAPER,2)
	else:
		block(p.x-8,y-12,16,12,NIGHT)
		block(p.x-6,y-10,12,8,tone)
		block(p.x-1,y-11,2,8,NIGHT)
		block(p.x-4,y-8,8,2,NIGHT)
	if game.mode == "play":
		var hint: String = game.pickup_hint(kit)
		if not hint.is_empty():
			center(hint, clampf(p.x, 67.0, 573.0), y-22, 10, PAPER)

func draw_atmosphere(camera: float) -> void:
	var moment: float = game.combat_clock
	var q: int = game.effective_quality
	if q <= 0:
		return
	var streaks: int = [0, 44, 90][q]
	if rain.size() != streaks*2:
		rain.resize(streaks*2)
	for index in range(streaks):
		var speed := 156.0 + 31.0 * (index % 4)
		var x := fposmod(index * 97.0 - camera * 0.74 - moment * speed*0.29,655.0)
		var y := fposmod(index * 47.4 + moment * speed,340.0)-16.0
		if game.stage == 1:
			# Ash/ember drift
			x = fposmod(index * 83.0 - camera * 0.22 + moment * 18.0, 660.0) - 10.0
			y = fposmod(index * 41.0 + moment * (18.0 + (index % 5) * 4.0), 340.0) - 10.0
			rain[index*2] = Vector2(x,y)
			rain[index*2+1] = Vector2(x + 3.0 + sin(moment + index)*2.0, y + 4.0)
		elif game.stage == 3:
			# Mystic sparks rising
			x = fposmod(index * 71.0 - camera * 0.18 + sin(moment*0.7 + index)*8.0, 660.0) - 10.0
			y = 340.0 - fposmod(index * 37.0 + moment * (14.0 + (index % 4) * 3.0), 360.0)
			rain[index*2] = Vector2(x,y)
			rain[index*2+1] = Vector2(x - 1.0, y - 5.0)
		else:
			rain[index*2] = Vector2(x,y)
			rain[index*2+1] = Vector2(x-0.015*speed,y+speed*0.052)
	var col := Color(0.70,0.84,0.98,0.26)
	if game.stage == 0:
		col = Color(0.95,0.84,0.62,0.10) # coastal dust
	elif game.stage == 1:
		col = Color(1.0,0.58,0.30,0.16) # embers
	elif game.stage == 3:
		col = Color(0.78,0.68,1.0,0.14) # shrine sparks
	draw_multiline(rain,col)
	if q >= 1:
		# Local lamp pools flickering on the walkable plane.
		var pool_col := Color("#9fc8ff") if game.stage == 2 else Color("#ffcf8a")
		for i in range(6):
			var px := fposmod(i*173.0 - camera*0.85, 760.0) - 60.0
			var fl := 0.82 + 0.18*sin(game.combat_clock*3.1 + i*1.7)
			draw_set_transform(Vector2(px, 214 + (i%3)*18), 0, Vector2(1,0.38))
			draw_texture_rect(game.scenery.soft, Rect2(-72,-72,144,144), false, Color(pool_col, 0.10*fl))
			draw_set_transform(Vector2.ZERO)
		# Slow cloud shadows give the stage an animated sky layer.
		if game.stage in [0,1]:
			for i in range(3):
				var cx := fposmod(i*260.0 - camera*0.9 + game.combat_clock*8.0, 800.0) - 80.0
				draw_texture_rect(game.scenery.soft, Rect2(cx-110, 188+i*16, 220, 90), false, Color(0.05,0.07,0.09,0.10))

func draw_deck(box: Rect2, height: float, camera: float, moving: bool) -> void:
	var screen := Rect2(box.position - Vector2(camera,0),box.size)
	if screen.end.x < 0 or screen.position.x > 640:
		return
	draw_texture_rect(game.scenery.soft,screen.grow_individual(34,8,34,26),false,Color(0.04,0.05,0.07,0.65))
	var ramp := 39.0
	var top := Rect2(screen.position + Vector2(ramp,-height), screen.size - Vector2(ramp*2.0,0.0))
	var tint: Color = PROP_TONES[game.stage]
	var edges := [screen.position.x, top.position.x, top.end.x, screen.end.x]
	var levels := [0.0, height, height, 0.0]
	for section in range(3):
		var left: float = edges[section]
		var right: float = edges[section+1]
		var left_y: float = screen.end.y - levels[section]
		var right_y: float = screen.end.y - levels[section+1]
		var front := PackedVector2Array([Vector2(left,left_y), Vector2(right,right_y), Vector2(right,screen.end.y+1), Vector2(left,screen.end.y+1)])
		draw_polygon(front,PackedColorArray([Color("#442b22"),Color("#442b22"),Color("#1c1a28"),Color("#1c1a28")]))
		if section == 1:
			for line in range(1,4):
				block(left,left_y+height*line/4.0,right-left,1,Color("#9e7257",0.4))
			draw_line(front[0],front[2],Color("#835c44"),3,true)
			draw_line(front[1],front[3],Color("#835c44"),3,true)
		var planks := PackedVector2Array([front[0] - Vector2(0,screen.size.y), front[1] - Vector2(0,screen.size.y), front[1], front[0]])
		var u_left := (left - screen.position.x) / screen.size.x
		var u_right := (right - screen.position.x) / screen.size.x
		var uv := PackedVector2Array([Vector2(u_left,0), Vector2(u_right,0), Vector2(u_right,1), Vector2(u_left,1)])
		var plank_tint := tint if section == 1 else tint * Color("#dcc7ab")
		draw_polygon(planks, PackedColorArray([plank_tint]), uv, WALKWAY)
		draw_line(front[0], front[1], Color("#c49a6a"), 1.0, true)
	for x in [top.position.x+8.0, top.end.x-8.0]:
		block(x,top.end.y+1,7,height-1,Color("#5c422c"))
		block(x,top.end.y+1,2,height-1,Color("#9d7250"))
	if moving:
		var edge_y := top.position.y + 6.0
		for direction in [-1.0, 1.0]:
			var x: float = top.get_center().x + direction * (top.size.x / 2.0 - 6.0)
			var hook := Vector2(x,edge_y)
			var rope := Vector2(x+direction*20.0,edge_y-57.0)
			draw_line(hook,rope,Color("#342634"),3.0,true)
			draw_line(hook,rope,Color("#af9371"),1.4,true)
			draw_circle(hook,4.0,Color("#352837"))
			draw_arc(hook,3.0,0,TAU,12,WARM,1.3,true)
			draw_line(rope,rope+Vector2(-direction*9,5),Color("#302837"),3,true)
			draw_circle(rope,3.0,Color("#bc8752"))

func draw_prop(prop: Dictionary, camera: float) -> void:
	var world_box: Rect2 = prop.rect
	var box := Rect2(world_box.position-Vector2(camera,0),world_box.size)
	if box.end.x < 0 or box.position.x > 640:
		return
	var art: Texture2D = DEBRIS if prop.damage >= 2 else TALL_CRATE if prop.tall else CRATE
	var width := box.size.x + 5.0
	var height := width * float(art.get_height()) / art.get_width()
	var base := Vector2(box.get_center().x, box.end.y - 4.0)
	draw_set_transform(base + Vector2(3.0, -1.0), 0, Vector2(width * 0.54, 5.5))
	draw_circle(Vector2.ZERO, 1.0, Color(0.07, 0.07, 0.13, 0.45), true, -1.0, true)
	draw_set_transform(Vector2(0,-game.render_origin.y))
	draw_texture_rect(art, Rect2(base - Vector2(width / 2.0, height), Vector2(width, height)), false, PROP_TONES[game.stage])
	if prop.damage == 1 and game.effective_quality > 0:
		var cut := base - Vector2(width * 0.35, height * 0.45)
		draw_polyline(PackedVector2Array([cut, cut + Vector2(13, 7), cut + Vector2(27, 1)]), Color("#f0c8a0"), 1.2, true)

func draw_world_fx() -> void:
	var origin: Vector2 = game.render_origin
	for mark in game.dangers:
		var point: Vector2 = mark.p-origin
		if point.x < -120 or point.x > 760:
			continue
		var col := Color(1,0.41,0.27,0.74)
		var charge := clampf(1.0-mark.left/mark.duration,0.03,1)
		draw_set_transform(point,0,Vector2(1,1.0/1.45))
		draw_circle(Vector2.ZERO,mark.radius,Color(0.95,0.31,0.22,0.14+charge*0.27))
		var segs := 14 if game.effective_quality == 0 else 26
		draw_arc(Vector2.ZERO,mark.radius,0,TAU,segs,col,2)
		draw_arc(Vector2.ZERO,mark.radius-4,-PI/2,TAU*charge-PI/2,maxi(10,segs-2),PAPER,2)
		draw_set_transform(Vector2.ZERO)
		block(point.x-1,point.y-4,2,8,PAPER)
		block(point.x-4,point.y-1,8,2,PAPER)
		if mark.kind == "lightning" and charge > 0.51:
			var fall := (charge-0.38)/0.62
			var crate_y := point.y-16-97*(1-fall*fall)
			draw_line(Vector2(point.x-14,crate_y-17),Vector2(point.x+2,crate_y+9),Color("#dce5ff"),3)
			draw_line(Vector2(point.x-14,crate_y-17),Vector2(point.x+2,crate_y+9),PAPER)
			draw_line(Vector2(point.x-20,crate_y-24),Vector2(point.x-11,crate_y-8),Color("#90c8ec80"),2)
	for shot in game.projectiles:
		var p: Vector2 = shot.p-origin
		if p.x < -80 or p.x > 720:
			continue
		block(p.x-4,p.y+1,9,3,Color(0.1,0.16,0.2,0.45))
		var tip: Vector2 = p-Vector2(0,24+shot.get("height",0.0))
		var tail: Vector2 = shot.v.normalized()
		var boss_dart: bool = shot.get("kind","") == "boss"
		var tint := MINT if shot.get("friendly",false) else (Color("#fc665e") if boss_dart else WARM)
		draw_line(tip-tail*34,tip-tail*6,Color(tint,0.55),2)
		draw_line(tip-tail*26+Vector2(0,2),tip-tail*8+Vector2(0,2),Color(tint,0.25),1)
		if boss_dart:
			draw_set_transform(tip,tail.angle())
			draw_colored_polygon(PackedVector2Array([Vector2(9,0),Vector2(-4,-5),Vector2(-2,0),Vector2(-4,5)]),PAPER)
			draw_set_transform(Vector2.ZERO)
		else:
			draw_star(tip,6,shot.age*29,tint)
	for fx in game.visuals:
		var point: Vector2 = fx.p-origin
		var fraction: float = fx.life/fx.max
		if fraction < 0.025:
			continue
		if point.x < -120 or point.x > 760 or point.y < -120 or point.y > 470:
			continue
		match fx.type:
			"echo":
				var c := Color(fx.get("color", Color("#e4a6db")))
				draw_arc(point,18+8*(1-fraction),0,TAU,24,Color(c,0.65*fraction),2)
				draw_arc(point,10+4*(1-fraction),0,TAU,20,Color(1,0.95,0.85,0.35*fraction),1)
				draw_line(point-Vector2(0,34*fraction),point+Vector2(0,6),Color(c,0.75*fraction),2)
				draw_line(point-Vector2(10,0),point+Vector2(10,0),Color(c,0.35*fraction),1)
			"dodge":
				draw_line(point,point-Vector2(fx.face*(19+10*(1-fraction)),4),Color(MINT,fraction*0.34),2)
				draw_line(point+Vector2(3,-12),point-Vector2(fx.face*22,16),Color(PAPER,fraction*0.25))
				draw_circle(point+Vector2(-fx.face*10,-2),4.0*fraction,Color(MINT,fraction*0.18))
			"splash":
				draw_line(point-Vector2(15*(1-fraction),0),point+Vector2(15*(1-fraction),0),Color(MINT,fraction),2)
			"crate":
				draw_arc(point,9+(1-fraction)*21,PI,TAU,15,Color(WARM,fraction),2)
				for i in range(4):
					block(point.x+(i-2)*9,point.y-i*3-(1-fraction)*15,5,3,Color(WARM,fraction))
			"heal":
				center(fx.label,point.x,point.y-(1.0-fraction)*27,14,Color(INK,fraction),true)
				center(fx.label,point.x,point.y-1-(1.0-fraction)*27,13,Color(MINT,fraction),true)
			"ring":
				var reach := lerpf(13,T.SPECIAL_RADIUS,1.0-fraction)
				draw_set_transform(point,0,Vector2(1,0.53))
				draw_arc(Vector2.ZERO,reach,0,TAU,32,Color(MINT,fraction),3)
				draw_arc(Vector2.ZERO,reach+4,0,TAU,32,Color(PAPER,fraction*0.78),1)
				draw_arc(Vector2.ZERO,reach*0.55,0,TAU,24,Color(WARM,fraction*0.35),1.5)
				draw_set_transform(Vector2.ZERO)
			"spark":
				draw_impact(point,fx,fraction)
			"damage":
				var pos := point-Vector2(0,(1.0-fraction)*24)
				center(fx.label,pos.x+1,pos.y+1,15,Color(INK,fraction),true)
				center(fx.label,pos.x,pos.y,15,Color(Color("#ffe499"),fraction),true)
			"landing":
				var spread: float = (1.0-fraction)*32
				for side in [-1.0,1.0]:
					var root := point+Vector2(side*spread,0)
					var tip := root+Vector2(side*(8+fraction*8),-6*(1-fraction))
					draw_line(root,tip,Color(PAPER,fraction*0.76),1.4,true)
					draw_texture_rect(game.scenery.soft,Rect2(root-Vector2(16,6),Vector2(32,10)),false,Color(fx.tint,fraction*0.65))
			"slash":
				draw_blade(point,fx,fraction)
			"blast":
				draw_arc(point,8+(1-fraction)*30,0,TAU,24,Color(WARM,fraction),3)
				draw_circle(point,6*fraction,Color(PAPER,fraction))
			"steam":
				for i in range(4):
					var offset := Vector2(sin(i*2.1)*9,-(1-fraction)*42-i*7)
					draw_circle(point+offset,5+(1-fraction)*6,Color(MINT,fraction*0.58))
			"rain":
				var target: Vector2 = (fx.get("target", fx.p)-origin).floor()
				var drop := point.lerp(target, clampf(1.0 - fraction, 0.0, 1.0))
				var tail := (drop - point).normalized() * 14.0
				var base_a: float = float(fx.get("alpha", 0.72))
				var c := Color(fx.get("color", Color("#d7f1ff")), (0.18 + 0.38 * fraction) * base_a)
				draw_line(drop - tail, drop, c, 1.5)
				draw_circle(drop, 1.6, Color(1, 1, 1, (0.12 + 0.22 * fraction) * base_a))
				if fraction < 0.25:
					draw_arc(target, 5 + (0.25 - fraction) * 22.0, 0, TAU, 12, Color(c, fraction * 2.0), 1.0)
			"fire","thorn","dart","lightning","spark":
				var base_col := PAPER if fx.type == "dart" else (MINT if fx.type == "spark" else WARM)
				draw_arc(point,8+(1-fraction)*25,0,TAU,21,Color(base_col,fraction*0.85),2)
				for i in range(6):
					var dist := (i-2.5)*6
					var wobble := sin(game.combat_clock*18.0 + i*1.7) * (2.0 if fx.type in ["fire","spark"] else 0.6)
					var start := point+Vector2(dist,0)
					var rise := fraction*24+i%3*8 + (4.0 if fx.type == "fire" else 0.0)
					var end := start+Vector2(dist*(1-fraction)+wobble,-rise)
					var col := base_col
					if fx.type == "fire" and i % 2 == 0:
						col = Color("#ffd27a")
					draw_line(start,end,Color(col,fraction),2)
				if fx.type == "spark":
					draw_circle(point + Vector2(0, -6*(1.0-fraction)), 2.0 + 1.5*fraction, Color(PAPER, fraction*0.7))

func draw_impact(p: Vector2, fx: Dictionary, f: float) -> void:
	var heavy: bool = fx.get("heavy",false)
	var side := float(fx.get("face",1))
	if side == 0:
		side = 1
	var tint := MINT if fx.get("magic",false) else Color("#ffae50")
	var radius := (38.0 if heavy else 25.0)*(1.4-0.55*f)
	# Ground contact smear anchors the hit to the walkable plane.
	draw_set_transform(p, 0.0, Vector2(1.0, 0.40))
	draw_arc(Vector2.ZERO, radius*0.58 + (1.0-f)*10.0, PI, TAU, 18, Color(PAPER, f*0.22), 2.0, true)
	draw_set_transform(Vector2.ZERO)
	# Directional core: brighter along the strike vector.
	var core := p + Vector2(side*radius*0.12, 0)
	draw_texture_rect(game.scenery.soft,Rect2(core-Vector2.ONE*radius,Vector2.ONE*radius*2),false,Color(tint,0.66*f))
	draw_texture_rect(game.scenery.soft,Rect2(p-Vector2.ONE*radius*1.5,Vector2.ONE*radius*3),false,Color(tint,0.12*f*f))
	var rays := 12 if heavy else 8
	for i in rays:
		var d := Vector2.from_angle(0.22+TAU*i/rays)
		d.x *= side
		var r := radius*(0.56+0.24*(i%3))*(1.30 if d.x*side>0 else 0.68)
		var root := p+d*r*(1.0-f)
		var w := d.orthogonal()*f*(2.3 if heavy else 1.55)
		draw_colored_polygon(PackedVector2Array([root+w,p+d*r,root-w]),Color(tint,f))
		draw_line(root,p+d*r*0.94,Color(PAPER,f),1.0)
	# Directional debris arcs: three short streaks pushed away from the hit.
	for i in 3:
		var drift := Vector2(-side*(12.0+i*8.0)*(1.0-f), -7.0 - i*5.0*(1.0-f))
		var dp := p + Vector2(-side*7.0, 3.0) + drift
		draw_line(dp, dp + Vector2(-side*(6.0+i*2.0), -3.0-i), Color(PAPER, f*(0.24 - i*0.05)), 1.2, true)
	# Secondary shock ring, offset toward the direction of force.
	draw_arc(core, radius*0.62, 0, TAU, 26, Color(tint,f*0.28), 1.3, true)
	draw_star(p,(12.0 if heavy else 8.0)*f,0.26*side,Color(PAPER,f))
	if heavy:
		draw_circle(core, 3.5 + 4.5*f, Color(PAPER, f*0.20))
		draw_arc(p,radius*0.82,0,TAU,28,Color(PAPER,f*0.66),1.7,true)
		draw_arc(p,radius*1.06,0,TAU,28,Color(WARM,f*0.20),1.0,true)
		# Cracked flash shards for heavy hits.
		for i in 5:
			var a := 0.5 + i*1.1
			var d2 := Vector2.from_angle(a)
			d2.x *= side
			draw_line(p + d2*radius*0.5, p + d2*radius*1.02, Color(tint, f*0.5), 1.4, true)
func draw_blade(p: Vector2, fx: Dictionary, f: float) -> void:
	var combo: int = fx.combo
	var spin := combo == 3
	var tint := Color("#ff7653") if fx.hostile else (WARM if combo == 2 or game.hero_style == 1 else MINT)
	if fx.hostile:
		tint = Color("#ff7653")
	elif combo == 2:
		tint = Color("#ffd27a") if game.hero_style == 0 else Color("#ff8a5c")
	var radius: float = fx.reach + (1.0-f)*6
	var start := (-2.7 if spin else -1.32)+(1.0-f)*0.92
	var span := (5.4 if spin else 2.12)*(0.72+0.28*f)
	if combo == 2:
		start = -1.9 + (1.0-f)*1.2
		span = 2.75*(0.72+0.28*f)
	var edge := PackedVector2Array()
	var strip := PackedVector2Array()
	var core := PackedVector2Array()
	var steps := 26 if spin else 14
	for k in range(steps+1):
		var u := float(k)/steps
		var d := Vector2.from_angle(start+span*u)
		d.x *= fx.face
		d.y *= 0.48 if spin else (-0.70 if combo == 1 else (0.86 if combo == 2 else 0.70))
		var thickness := (12 if spin else 8)*sin(PI*u)*f
		edge.append(p+d*radius)
		strip.append(p+d*(radius-thickness))
		core.append(p+d*(radius-thickness*0.42))
	strip.reverse()
	core.reverse()
	# Omit the common endpoints to avoid degenerate triangles.
	strip.remove_at(steps)
	strip.remove_at(0)
	var ribbon := edge.duplicate()
	ribbon.append_array(strip)
	draw_colored_polygon(ribbon,Color(tint,f*0.40))
	if core.size() > 2:
		draw_polyline(core,Color(tint,f*0.55),3.0*f,true)
	draw_polyline(edge,Color(tint,f*0.42),6.0*f,true)
	draw_polyline(edge,Color(PAPER,f),maxf(0.55,2.0*f),true)
	# Tip glint and trailing sparks sharpen the arc read at speed.
	var tip: Vector2 = edge[edge.size()-1]
	draw_circle(tip, 2.0 + 2.5*f, Color(PAPER, f*0.55))
	draw_line(tip, tip + (tip - edge[edge.size()-3]).normalized()*10.0*f, Color(tint, f*0.5), 1.5, true)
	if combo == 2 or spin:
		var mid: Vector2 = edge[edge.size()/2]
		draw_star(mid, (5.0 if spin else 3.6)*f, 0.3*fx.face, Color(PAPER, f*0.7))
func draw_star(point: Vector2, radius: float, phase: float, color: Color) -> void:
	if radius < 0.85:
		return
	var shape := PackedVector2Array()
	shape.resize(12)
	for index in range(12):
		var a := phase+index*TAU/12.0
		shape[index] = point+Vector2(cos(a),sin(a)) * (radius if index%3 == 0 else radius*0.39)
	draw_colored_polygon(shape,color)
	if radius > 4.0:
		draw_circle(point,1.3,INK)

func meter(x: float,y: float,w: float,h: float,f: float,tint: Color) -> void:
	block(x-1,y-1,w+2,h+2,Color("#090e1c"))
	block(x,y,w,h,Color("#3c3443"))
	var filled := w*clampf(f,0,1)
	if filled > 0:
		block(x,y,filled,h,tint)
		block(x,y,filled,1,Color(PAPER,0.55))
		block(x,y+h-1,filled,1,Color(INK,0.34))

func draw_hud() -> void:
	if game.mobile_mode:
		draw_mobile_hud()
		return
	var top := 360-T.HUD_HEIGHT
	var accent := MINT if game.hero_style == 0 else WARM
	block(0,top,640,T.HUD_HEIGHT,Color("#101626"))
	block(0,top,640,1,Color("#b57957"))
	block(0,top+1,640,1,Color("#49333c"))
	block(0,top+2,640,5,Color(1,1,1,0.016))
	block(0,top+7,640,1,Color(0,0,0,0.22))
	block(0,top+2,196,1,Color(accent,0.20))
	block(0,top+2,49,42,Color("#263246"))
	draw_texture_rect(PORTRAIT,Rect2(5,top+3,40,40),false)
	block(48,top+3,2,40,accent)
	text("REN",Vector2(58,top+15),12,PAPER,true)
	text("×%d" % game.bank,Vector2(85,top+15),10,SOFT)
	text("SOMBRA" if game.hero_style == 0 else "ECLIPSE",Vector2(116,top+15),9,accent)
	var hp: float = game.hero.health
	var health_color := Color("#ff655b") if hp <= 3 else (PAPER if game.hero.flash > 0 else Color("#60d4b4"))
	meter(58,top+19,110,9,hp/T.PLAY_HEALTH,health_color)
	if trailing_hp > hp:
		block(58+11*hp,top+19,(trailing_hp-hp)*11,9,Color("#ffae76"))
	if hp <= 3 and game.mode == "play":
		block(58,top+19,110,9,Color(1.0,0.35,0.3,0.08+0.06*sin(game.combat_clock*8.0)))
	for i in range(1,T.PLAY_HEALTH):
		block(57+i*11,top+19,1,9,NIGHT)
	var charged: bool = game.focus >= T.FOCUS_COST
	meter(58,top+33,110,5,game.focus/100.0,Color("#ffb647") if charged else Color("#a690dc"))
	for i in [44,88]:
		block(57+i,top+32,2,7,INK)
	draw_star(Vector2(186,top+15),6.0,0.2,MINT)
	text("×%d" % game.stars,Vector2(196,top+19),11,PAPER)
	text("LISTA" if charged else "FOCO",Vector2(181,top+36),9,Color("#ffcf79") if charged else SOFT,true)
	for x in [223,428,530]:
		block(x,top+8,1,29,Color("#384056"))
	if game.score != _shown_score:
		_shown_score = game.score
		_score_pulse = 1.0
	text("PUNTOS",Vector2(441,top+16),9,SOFT)
	var sp: float = _score_pulse
	text("%08d" % game.score, Vector2(440, top+34 - 2.0*sp), 15 + int(round(2.0*sp)), PAPER.lerp(WARM, sp), true)
	text("SECTOR %02d/04" % (game.stage+1),Vector2(543,top+16),10,SOFT)
	for i in range(4):
		block(544+i*21,top+22,18,5,MINT if i < game.wave else (WARM if i == game.wave and game.active else Color("#383e52")))
	var progress := clampf(game.hero.position.x/game.stage_width(),0,1)
	block(544,top+33,55,2,Color("#393344"))
	block(544,top+33,55*progress,2,WARM)
	text("%d%%" % int(100*progress),Vector2(604,top+37),9,SOFT)
	if game.string_hits >= 3 and game.mode == "play":
		var hits: int = game.string_hits
		var rank := "S" if hits >= 20 else ("A" if hits >= 14 else ("B" if hits >= 8 else "C"))
		var bump := 3.0*smoothstep(T.COMBO_WINDOW-0.16,T.COMBO_WINDOW,game.string_time)
		var frac: float = clampf(game.string_time/T.COMBO_WINDOW, 0.0, 1.0)
		var rank_col := Color("#ffe27a") if hits >= 14 else WARM
		block(514,64-bump,122,31,Color("#101626da"))
		block(514,64-bump,2,31,rank_col)
		text("%02d" % hits,Vector2(524,86-bump),21,PAPER,true)
		text("GOLPES",Vector2(558,84-bump),10,rank_col,true)
		if not rank.is_empty():
			center(rank,620,85-bump,14,rank_col,true)
		block(516,93-bump,114*frac,2,accent)
		draw_arc(Vector2(620,79-bump), 11.0, -PI*0.5, -PI*0.5+TAU*frac, 14, Color(rank_col,0.85), 1.6, true)
	for enemy in game.enemies:
		if enemy.role != "boss" or enemy.health <= 0:
			continue
		var phase := "III" if enemy.eclipse_phase else ("II" if enemy.reinforced else "I")
		var phase_col := WARM if enemy.eclipse_phase else MINT
		text(game.BOSSES[game.stage],Vector2(235,top+17),10,WARM,true)
		text("FASE "+phase,Vector2(375,top+17),9,phase_col)
		meter(235,top+24,181,9,float(enemy.health)/enemy.max_health,PAPER if enemy.flash > 0 else Color("#ec6258"))
		for i in ([0.333,0.5] if game.stage == 3 else [0.5]):
			block(235+181*i,top+24,1,9,INK)
		if enemy.eclipse_phase and game.effective_quality > 0:
			draw_arc(Vector2(416, top+20), 6, 0, TAU, 14, Color(WARM, 0.35 + 0.15*sin(game.combat_clock*8.0)), 1.2, true)
		return
	center(game.NAMES[game.stage],326,top+20,12,PAPER,true)
	center("OLEADA  %02d / 04" % (game.wave+1) if game.wave<4 else "SALIDA ABIERTA",326,top+35,9,accent)

func draw_mobile_hud() -> void:
	var top := 360 - T.HUD_HEIGHT
	block(0, top, 640, T.HUD_HEIGHT, NIGHT)
	block(0, top, 640, 2, TEAL)
	text("REN", Vector2(14, top + 17), 15, PAPER, true)
	text("×%d" % game.bank, Vector2(59, top + 17), 14, WARM, true)
	for i in range(T.PLAY_HEALTH):
		block(14 + i * 13, top + 23, 10, 10,
			WARM if i < game.hero.health and i < 3 else (MINT if i < game.hero.health else Color("#283b47")))
	block(14, top + 37, 128, 4, Color("#383344"))
	block(14, top + 37, game.focus * 1.28, 4, Color("#ffd78d") if game.focus >= T.FOCUS_COST else Color("#9279a8"))
	draw_star(Vector2(172, top + 24), 8, .22, MINT)
	text("%d" % game.stars, Vector2(185, top + 30), 17, PAPER, true)
	var boss_up := false
	for enemy in game.enemies:
		if enemy.role == "boss" and enemy.health > 0:
			text(game.BOSSES[game.stage], Vector2(222, top + 19), 12, WARM, true)
			block(222, top + 27, 190, 6, Color("#4f4047"))
			block(222, top + 27, 190.0 * enemy.health / enemy.max_health, 6, WARM)
			boss_up = true
			break
	if not boss_up:
		center(game.NAMES[game.stage], 326, top + 28, 13, MINT, true)
	text("PUNTOS", Vector2(448, top + 15), 12, SOFT, true)
	text("%08d" % game.score, Vector2(445, top + 37), 20, PAPER, true)
	text("SECTOR %d/4" % (game.stage + 1), Vector2(557, top + 17), 12, SOFT, true)
	for i in range(4):
		block(557 + i * 17, top + 25, 13, 6, MINT if i < game.wave else (WARM if i == game.wave and game.active else Color("#383340")))
	block(557, top + 36, 64.0 * clampf(game.hero.position.x / game.stage_width(), 0.0, 1.0), 4, TEAL)

func draw_prompts() -> void:
	if game.stage_intro > 0.0:
		return
	if game.banner > 0:
		var boss: bool = game.active and game.wave == 3
		var title: String = game.BOSSES[game.stage] if boss else game.NAMES[game.stage]
		var label := "ALERTA DE JEFE" if boss else ("SECTOR %02d" % (game.stage+1))
		var accent := WARM if boss else MINT
		var offset := -84.0*(1.0-smoothstep(0.0,0.26,game.banner))
		var slide := 1.0 - smoothstep(0.0,0.30,game.banner)
		if boss:
			var band := 10.0*smoothstep(0.0,0.2,slide)
			block(0,46,640,band,Color(0.02,0.02,0.05,0.92))
			block(0,314-band,640,band,Color(0.02,0.02,0.05,0.92))
		block(150,18+offset,340,52,Color("#0d1524f2"))
		block(150,18+offset,340,2,accent)
		block(150,69+offset,340,1,Color(accent,0.42))
		block(150,18+offset,3,52,Color(accent,0.55))
		text("%02d" % (game.stage+1), Vector2(162,59+offset), 34, Color(accent,0.16), true)
		center(label, 334, 33+offset, 9, accent, true)
		center(title, 334, 56+offset, 18, PAPER, true)
		for x in [186, 432]:
			block(x,30+offset,58,1,Color(accent,0.5))
		if boss and game.effective_quality > 0:
			var ring: float = 24.0 + 26.0*(1.0-slide)
			draw_arc(Vector2(320,44+offset), ring, 0, TAU, 30, Color(accent,0.20*slide), 2.0, true)
			draw_arc(Vector2(320,44+offset), ring*0.7, game.combat_clock*1.4, TAU*0.62+game.combat_clock*1.4, 18, Color(PAPER,0.22*slide), 1.0, true)
	elif not game.active:
		var shift := floorf(sin(game.combat_clock*6)*4)
		block(534+shift,111,86,28,Color("#102338e2"))
		text("SALIDA  »" if game.wave >= 4 else "AVANZÁ  »",Vector2(544+shift,130),13,MINT,true)
		if game.wave >= 4:
			var gate: float = game.stage_width()-62-game.camera_x
			if gate < 625:
				draw_line(Vector2(gate,182),Vector2(gate,296),Color(MINT,0.35),2)
				for i in range(5):
					block(gate-5,189+i*22,11,2,Color(MINT,0.6))
func draw_title() -> void:
	var moment := Time.get_ticks_msec() / 1000.0
	draw_texture_rect(COVER, Rect2(-5 - 4 * sin(moment * 0.21), -2, 650, 366), false)
	for index in range(9):
		var x := fposmod(index * 92.0 + moment * (10.0 + index), 660.0) - 10.0
		var y := fposmod(index * 47.0 - moment * 6.0, 350.0)
		draw_circle(Vector2(x,y), 0.8 + float(index % 2) * 0.38, Color(1.0, 0.73, 0.43, 0.42), true, -1.0, true)

	var shade := PackedVector2Array([Vector2.ZERO,Vector2(388,0),Vector2(323,360),Vector2(0,360)])
	draw_polygon(shade,PackedColorArray([Color("#080f20ba"),Color("#080f2000"),Color("#080f2000"),Color("#080f20ac")]))
	draw_circle(Vector2(45,40),10,WARM)
	draw_circle(Vector2(48,38),9,Color("#12192a"))
	block(65,40,229,1,Color(WARM,0.56))
	draw_star(Vector2(297,40),4,0,WARM)
	text("SOMBRA",Vector2(33,102),56,Color("#101427a6"),true)
	text("DEL ECLIPSE",Vector2(36,141),37,Color("#101427a6"),true)
	text("SOMBRA", Vector2(32, 100), 56, PAPER, true)
	text("DEL ECLIPSE", Vector2(35, 139), 37, WARM, true)
	var sheen: float = fposmod(moment*0.16, 1.0)
	var sheen_x: float = 20.0 + sheen*420.0
	if sheen < 0.55:
		draw_colored_polygon(PackedVector2Array([Vector2(sheen_x,96),Vector2(sheen_x+26,96),Vector2(sheen_x+8,146),Vector2(sheen_x-18,146)]), Color(1.0,0.96,0.86,0.07))
	block(36,282,220,1,Color(WARM,0.5))
	if not game.mobile_mode:
		var quick: bool = game.hero_style == 0
		text("Más velocidad y ataque rápido" if quick else "Más alcance y daño en el remate",Vector2(36,309),11,MINT if quick else WARM,true)
	if game.mobile_mode:
		button(Rect2(35, 148, 289, 48), "Jugar", game.begin, true)
		button(Rect2(35, 206, 91, 36), "Sectores", game.open_sectors)
		button(Rect2(134, 206, 91, 36), "Controles", game.open_submenu.bind("controls"))
		button(Rect2(233, 206, 91, 36), "Opciones", game.open_submenu.bind("options"))
		button(Rect2(35, 255, 141, 35), "Sombra veloz", game.set_style.bind(0), game.hero_style == 0)
		button(Rect2(183, 255, 141, 35), "Eclipse pesado", game.set_style.bind(1), game.hero_style == 1)
		text("RÉCORD %08d" % game.best, Vector2(36, 317), 12, MINT)
		return
	button(Rect2(35, 153, 264, 34), "Jugar", game.begin, true)

	button(Rect2(35, 194, 82, 27), "Sectores", game.open_sectors)
	button(Rect2(126, 194, 82, 27), "Controles", game.open_submenu.bind("controls"))
	button(Rect2(217, 194, 82, 27), "Opciones", game.open_submenu.bind("options"))
	text("ESTILO DE COMBATE", Vector2(36, 243), 10, SOFT, true)
	button(Rect2(35, 250, 128, 27), "1  Sombra veloz", game.set_style.bind(0), game.hero_style == 0)
	button(Rect2(171, 250, 128, 27), "2  Eclipse pesado", game.set_style.bind(1), game.hero_style == 1)
	text("RÉCORD %08d" % game.best, Vector2(36, 293), 10, MINT)
	text("AUDIO %s" % ("NO" if game.muted or game.mute_lock else "SÍ"), Vector2(202, 293), 10, SOFT)
	text("%d FPS  ·  CALIDAD %s" % [game.fps_limit, game.quality_name()], Vector2(36, 325), 9, Color(SOFT,0.85))
	text("F10 FPS   ·   F11 PANTALLA   ·   M AUDIO", Vector2(36, 341), 9, Color(SOFT,0.7))

func draw_dialog(title: String,message: String,label: String,action: Callable) -> void:
	block(0,0,640,360,Color("#0a162bc4"))
	var terminal: bool = game.mode in ["win","over","clear"]
	var top := 70.0 if terminal else 78.0
	var height := 222.0 if terminal else 206.0
	var accent := WARM if game.mode in ["over","win"] else MINT
	block(102,top-2,436,height+4,Color(0.02,0.03,0.06,0.55))
	block(106,top,428,height,Color("#111f2af8"))
	block(106,top,428,2,accent)
	block(106,top+2,428,1,Color(accent,0.35))
	block(132,top+22,36,2,accent)
	text(title,Vector2(132,top+52),26,PAPER,true)
	text(message,Vector2(133,top+74),11,SOFT)
	if terminal:
		text("BAJAS %d    SECRETOS %d    BOTÍN %d" % [game.stats.kills,game.stats.secrets,game.stats.loot],Vector2(133,top+97),11,MINT)
		text("COMBOS MÁX %d    ESQUIVAS %d" % [int(game.stats.get("combo",0)),int(game.stats.get("evaded",0))],Vector2(133,top+111),10,SOFT)
	else:
		var quick: bool = game.hero_style == 0
		text("SOMBRA VELOZ" if quick else "ECLIPSE PESADO",Vector2(133,top+74),10,MINT if quick else WARM,true)
		text(game.NAMES[game.stage],Vector2(270,top+74),10,PAPER,true)
		text("OLEADA %d/4    %d S    %08d PTS" % [mini(4,game.wave+1),int(game.sector_time),game.score],Vector2(133,top+90),10,SOFT)
	var primary_y := top+139.0 if terminal else top+98.0
	button(Rect2(132,primary_y,376,32),label,action,true)
	if game.mode == "pause":
		button(Rect2(132,top+139,117,27),"Reiniciar",game.begin)
		button(Rect2(261,top+139,117,27),"Menú principal",game.to_title)
		button(Rect2(391,top+139,117,27),"Opciones",game.open_submenu.bind("options"))
		button(Rect2(132,top+173,376,24),"Controles",game.open_submenu.bind("controls"))
	elif terminal:
		button(Rect2(132,top+178,180,27),"Menú principal",game.to_title)
func draw_controls() -> void:
	draw_texture_rect(COVER, Rect2(0,0,640,360), false, Color("#4f5364"))
	block(0,0,640,360,Color("#101c28b0"))
	text("CONTROLES", Vector2(28,48), 28, PAPER, true)
	button(Rect2(525,22,87,27), "Volver", game.close_submenu)
	block(24,65,592,260,Color("#101c28ec"))
	outline(24,65,592,260,Color("#78929d"))
	text("ACCIÓN", Vector2(40,85), 11, WARM, true)
	if game.mobile_mode:
		text("MANDO TÁCTIL", Vector2(315, 85), 13, WARM, true)
		for index in MOBILE_CONTROL_ROWS.size():
			var row: Array = MOBILE_CONTROL_ROWS[index]
			var y := 93.0 + 25.0 * index
			if index % 2 == 0:
				block(32, y, 576, 25, Color("#233442"))
			text(row[0], Vector2(40, y + 17), 15, PAPER)
			text(row[1], Vector2(315, y + 17), 15, MINT)
		return
	text("TECLAS", Vector2(288,85), 11, WARM, true)
	for index in CONTROL_ROWS.size():
		var row: Array = CONTROL_ROWS[index]
		var y := 92.0 + 17.0 * index
		if index % 2 == 0:
			block(32,y,576,17,Color("#233442"))
		text(row[0], Vector2(40,y+12), 11, PAPER)
		text(row[1], Vector2(288,y+12), 11, MINT)
	text("Esc Volver", Vector2(28,344), 10, SOFT)

func draw_sectors() -> void:
	draw_texture_rect(COVER, Rect2(0,0,640,360), false, Color("#4f5364"))
	block(0,0,640,360,Color("#101c28b8"))
	text("SECTORES", Vector2(28,48), 28, PAPER, true)
	text("ELEGÍ UN FRENTE DE COMBATE", Vector2(29,63), 9, MINT)
	button(Rect2(525,22,87,27), "Volver", game.to_title)
	var accents := [MINT, Color("#a8dc9a"), Color("#8fb7ff"), Color("#d7b6ff")]
	for i in range(4):
		var cx := 28.0 + float(i % 2) * 296.0
		var cy := 72.0 + floorf(i / 2.0) * 136.0
		var card := Rect2(cx, cy, 288, 122)
		var hovering := card.has_point(pointer)
		if hovering:
			card.position.y -= 3.0
		if not _previews.has(i):
			_previews[i] = load(SECTOR_ART_PATHS[i][2])
		var preview: Texture2D = _previews[i]
		block(card.position.x+4,card.position.y+5,288,122,Color(0.01,0.02,0.04,0.45))
		draw_texture_rect(preview, Rect2(card.position.x,card.position.y,288,96), false, Color.WHITE if hovering else Color("#cfd6dc"))
		block(card.position.x,card.position.y+96,288,26,Color("#203341" if hovering else "#14232f"))
		block(card.position.x,card.position.y+96,288,2,accents[i])
		outline(card.position.x,card.position.y,288,122,accents[i] if hovering else Color("#78929d"))
		text("%02d" % (i+1), Vector2(card.position.x+10,card.position.y+114), 12, accents[i], true)
		text(game.NAMES[i], Vector2(card.position.x+32,card.position.y+114), 12, PAPER, true)
		var right := card.end.x
		block(right-155,card.position.y+73,155,20,Color("#101626e8"))
		center(game.BOSSES[i],right-77,card.position.y+87,10,accents[i],true)
		buttons[card] = game.begin_at.bind(i)
	text("1–4 Seleccionar   Esc Volver", Vector2(28,343), 10, SOFT)
func draw_options() -> void:
	draw_texture_rect(COVER, Rect2(0,0,640,360), false, Color("#4f5364"))
	block(0,0,640,360,Color("#101c28a8"))
	block(24,65,430,272,Color("#101c28ec"))
	outline(24,65,430,272,Color("#78929d"))
	text("OPCIONES", Vector2(28,48), 28, PAPER, true)
	button(Rect2(525,22,87,27), "Volver", game.close_submenu)
	var rates := "%d FPS" % game.fps_limit
	var qname: String = game.quality_name()
	option_row(1, "Resolucion de ventana", game.res_label(), game.cycle_resolution)
	option_row(2, "Limite de FPS", rates, game.toggle_rate)
	option_row(3, "Perfil grafico", qname, game.cycle_quality)
	option_row(4, "Volumen", "%+d dB" % int(game.mix_volume_db), game.cycle_volume)
	option_row(5, "Modo de pantalla", "Pantalla completa" if game.fullscreen else "Ventana", game.toggle_window)
	option_row(6, "Audio", "Silenciado" if game.muted or game.mute_lock else "Activo", game.toggle_sound)
	text("Auto ajusta calidad segun FPS reales. 60/120 FPS seleccionables.", Vector2(40,304), 9, MINT)
	var eff_name: String = ["BAJO","MEDIO","ALTO"][game.effective_quality]
	text("PERFIL ACTIVO: %s   ·   VENTANA %s" % [eff_name, game.res_label()], Vector2(40,320), 10, WARM, true)
	text("Esc Volver", Vector2(28,344), 10, SOFT)

func option_row(number: int, label: String, value: String, action: Callable) -> void:
	var y := 78.0 + (number - 1) * 38.0
	text(str(number), Vector2(40,y+18), 11, WARM, true)
	text(label, Vector2(59,y+18), 13, PAPER, true)
	button(Rect2(236,y,193,27), value, action)
	if number < 6:
		block(40,y+32,389,1,Color("#546b7588"))
