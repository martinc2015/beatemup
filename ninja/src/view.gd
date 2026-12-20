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
const SECTOR_ART := {
	0: [preload("res://assets/scenery/coast_panorama.webp"), preload("res://assets/scenery/coast_floor.webp"), preload("res://assets/scenery/coast_preview.webp"), 1110.0],
	1: [preload("res://assets/scenery/forest_panorama.webp"), preload("res://assets/scenery/forest_floor.webp"), preload("res://assets/scenery/forest_preview.webp"), 1060.0],
	2: [preload("res://assets/scenery/storm_panorama.webp"), preload("res://assets/scenery/storm_floor.webp"), preload("res://assets/scenery/storm_preview.webp"), 940.0],
	3: [preload("res://assets/scenery/sanctuary_panorama.webp"), preload("res://assets/scenery/sanctuary_floor.webp"), preload("res://assets/scenery/sanctuary_preview.webp"), 880.0],
}
const FLOOR_TILE_WIDTH := 560.0
const FLOOR_BACK := 156.0
const FLOOR_EDGE := 316.0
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
		set_process(false)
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
	var top := floorf(maxf(0.0, room.y - height - 289.0) * 0.32) if dock else 0.0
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
		grade_rect.visible = game.quality == 2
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
		var zoom: float = game.world.get_child(0).mobile_zoom
		draw_set_transform(MOBILE_ZOOM_PIVOT * (1.0 - zoom), 0.0, Vector2.ONE * zoom)
	draw_world_fx()
	if game.mobile_mode:
		draw_set_transform(Vector2.ZERO)
	draw_texture(VIGNETTE,Vector2.ZERO,Color(1,1,1,0.38))
	# grano de textura retirado: lo provee el shader de grado (iteracion 99)
	if game.mode == "play" and game.hero.health <= 3 and game.hero.health > 0:
		var low_pulse := 0.10+0.08*sin(game.combat_clock*6.0)
		block(0,44,640,3,Color(1.0,0.25,0.2,low_pulse))
		block(0,313,640,3,Color(1.0,0.25,0.2,low_pulse))
		block(0,44,3,272,Color(1.0,0.25,0.2,low_pulse))
		block(637,44,3,272,Color(1.0,0.25,0.2,low_pulse))
	var grade_tint: Color = [Color(0.98,0.80,0.72,0.055),Color(0.72,0.96,0.86,0.055),Color(0.70,0.80,1.0,0.065),Color(0.86,0.72,1.0,0.06)][game.stage]
	block(0,44,640,272,grade_tint)
	if game.stage == 2 and game.mode == "play":
		var flash_wave := sin(game.combat_clock*3.7)*sin(game.combat_clock*9.1+1.3)
		if flash_wave > 0.94:
			block(0,44,640,272,Color(0.85,0.9,1.0,(flash_wave-0.94)*2.2))
	if game.freeze > 0.015:
		block(0,44,640,272,Color(1,1,1,minf(0.22,game.freeze*1.6)))
	draw_hud()
	if game.mode == "play":
		draw_prompts()
		if game.rate_banner > 0:
			block(526,34,97,21,Color("#13263ae8"))
			center("LÍMITE %s" % ("∞" if game.fps_limit == 0 else str(game.fps_limit)),574,48,10,MINT)
	if game.fade > 0.01:
		block(0,0,640,360,Color(0,0,0,game.fade))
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
	draw_rect(box.grow(2),NIGHT)
	draw_rect(box,color)
	if focused:
		draw_rect(box.grow(2), MINT, false, 2.0)
	draw_rect(box, MINT if hot else (Color("#ffd49b") if primary else Color("#55717a")),false)
	center(title,box.get_center().x,box.get_center().y+4,13,INK if primary else PAPER,true)
	buttons[box] = action

func draw_scene() -> void:
	var camera: float = game.camera_x
	draw_sector_art(camera)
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

func draw_sector_art(camera: float) -> void:
	var art: Array = SECTOR_ART[game.stage]
	var panorama_width: float = art[3]
	var progress := clampf(camera / (game.stage_width() - 640.0), 0.0, 1.0)
	draw_texture_rect(art[0], Rect2(-progress * (panorama_width - 640.0), 0, panorama_width, FLOOR_BACK), false)
	var floor_offset := fposmod(camera, FLOOR_TILE_WIDTH)
	var floor_box := Rect2(-floor_offset, FLOOR_BACK, FLOOR_TILE_WIDTH, FLOOR_EDGE - FLOOR_BACK)
	while floor_box.position.x < 640.0:
		draw_texture_rect(art[1], floor_box, false)
		floor_box.position.x += FLOOR_TILE_WIDTH
	if game.stage == 2:
		draw_atmosphere(camera)

func draw_pickup(kit: Dictionary, camera: float) -> void:
	var p: Vector2 = (kit.p-Vector2(camera,0)).floor()
	var y: float = p.y-9-game.height_at(kit.p)-sin(kit.clock*4.5)*3.0
	var kind: String = kit.get("kind","heal")
	var tone := MINT if kind == "heal" else (WARM if kind == "relic" else PAPER)
	block(p.x-8,p.y-game.height_at(kit.p)-2,16,3,Color("#24233473"))
	draw_circle(Vector2(p.x,y-4),13,Color(tone,0.17))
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
	var streaks: int = [38, 76, 125][game.quality]
	for index in range(streaks):
		var x := fposmod(index * 97.0 + 56.0 * cos(index) - camera * 0.74 + moment * 68.0, 655.0)
		var y := fposmod(index * 47.4 + moment * 135.0, 324.0)
		draw_line(Vector2(x,y), Vector2(x - 2.0,y + 10.0 + index % 5), Color(0.62,0.74,0.86,0.16 + float(index % 5) * 0.028))

func draw_deck(box: Rect2, height: float, camera: float, moving: bool) -> void:
	var screen := Rect2(box.position - Vector2(camera,0),box.size)
	if screen.end.x < 0 or screen.position.x > 640:
		return
	draw_rect(screen.grow(4), Color(0.04,0.05,0.07,0.18))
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
		draw_colored_polygon(front, Color("#483024"))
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
			draw_line(Vector2(x,edge_y), Vector2(x+direction*20.0,edge_y-57.0), Color("#af9371"), 2.0, true)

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
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(art, Rect2(base - Vector2(width / 2.0, height), Vector2(width, height)), false, PROP_TONES[game.stage])
	if prop.damage == 1:
		var cut := base - Vector2(width * 0.35, height * 0.45)
		draw_polyline(PackedVector2Array([cut, cut + Vector2(13, 7), cut + Vector2(27, 1)]), Color("#f0c8a0"), 1.2, true)

func draw_world_fx() -> void:
	var origin := Vector2(floorf(game.camera_x),0)
	for mark in game.dangers:
		var point: Vector2 = (mark.p-origin).floor()
		var col := Color(1,0.41,0.27,0.74)
		var charge := clampf(1.0-mark.left/mark.duration,0.03,1)
		draw_set_transform(point,0,Vector2(1,1.0/1.45))
		draw_circle(Vector2.ZERO,mark.radius,Color(0.95,0.31,0.22,0.14+charge*0.27))
		draw_arc(Vector2.ZERO,mark.radius,0,TAU,26,col,2)
		draw_arc(Vector2.ZERO,mark.radius-4,-PI/2,TAU*charge-PI/2,24,PAPER,2)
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
		var p: Vector2 = (shot.p-origin).floor()
		block(p.x-4,p.y+1,9,3,Color(0.1,0.16,0.2,0.45))
		var tip: Vector2 = p-Vector2(0,24+shot.get("height",0.0))
		var tail := Vector2(signf(shot.v.x),0)
		var tint := MINT if shot.get("friendly",false) else WARM
		draw_line(tip-tail*34,tip-tail*6,Color(tint,0.55),2)
		draw_line(tip-tail*26+Vector2(0,2),tip-tail*8+Vector2(0,2),Color(tint,0.25),1)
		draw_star(tip,6,shot.age*29,tint)
	for fx in game.visuals:
		var point: Vector2 = (fx.p-origin).floor()
		var fraction: float = fx.life/fx.max
		var color := Color(PAPER, fraction)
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
				draw_set_transform(Vector2.ZERO)
			"spark":
				var spread := 8+(1-fraction)*15
				for i in range(6):
					var ray := Vector2.from_angle(i*TAU/6+0.42)
					draw_line(point+ray*3,point+ray*spread,color,2)
				block(point.x-2,point.y-2,5,5,WARM)
				draw_circle(point,3.0+(1.0-fraction)*7.0,Color(1.0,0.9,0.7,fraction*0.75))
				for j in range(4):
					var ray2 := Vector2.from_angle(j*TAU/4+0.8)
					draw_line(point+ray2*4,point+ray2*(spread+9),Color(MINT,fraction*0.8),2)
			"slash":
				var from := -1.53 if fx.face > 0 else 1.60
				var reach: float = 32+fx.combo*5+(1.0-fraction)*14.0
				var ribbon := PackedVector2Array()
				var sweep := from+2.05 if fx.combo < 3 else from+TAU*0.92
				for k in range(9):
					var ang := lerpf(from,sweep,float(k)/8.0)
					ribbon.append(point+Vector2.from_angle(ang)*reach*0.45)
				for k in range(8,-1,-1):
					var ang2 := lerpf(from,sweep,float(k)/8.0)
					ribbon.append(point+Vector2.from_angle(ang2)*reach)
				draw_colored_polygon(ribbon,Color(MINT,fraction*0.26))
				draw_arc(point,reach,from,from+2.05 if fx.combo < 3 else from+TAU,20,color,3)
				draw_arc(point,reach-4,from+0.13,from+1.68,15,Color(MINT,fraction),1)
				if fx.combo == 2:
					draw_arc(point,reach+5,from+0.32,from+1.85,16,Color(WARM,fraction),2)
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
			"fire","thorn","dart","lightning":
				draw_arc(point,8+(1-fraction)*25,0,TAU,21,Color(WARM,fraction),2)
				for i in range(6):
					var dist := (i-2.5)*6
					var start := point+Vector2(dist,0)
					var end := start+Vector2(dist*(1-fraction),-(fraction*24+i%3*8))
					draw_line(start,end,Color(PAPER if fx.type == "dart" else WARM,fraction),2)

func draw_star(point: Vector2, radius: float, phase: float, color: Color) -> void:
	var shape := PackedVector2Array()
	for index in range(12):
		var a := phase+index*TAU/12
		shape.append(point+Vector2.from_angle(a) * (radius if index%3 == 0 else radius*0.39))
	draw_colored_polygon(shape,color)
	draw_circle(point,1.3,INK)

func draw_hud() -> void:
	if game.mobile_mode:
		draw_mobile_hud()
		return
	var top := 360-T.HUD_HEIGHT
	block(0,top,640,T.HUD_HEIGHT,NIGHT)
	block(0,top,640,1,TEAL)
	block(0,top+2,640,1,Color("#2a4a52"))
	block(11,top+3,38,38,Color("#223749"))
	outline(11,top+3,38,38,TEAL)
	draw_texture_rect(PORTRAIT,Rect2(13,top+5,34,34),false)
	text("REN",Vector2(58,top+15),12,PAPER,true)
	text("ESTILO %s" % ("SOMBRA" if game.hero_style == 0 else "ECLIPSE"),Vector2(245,top+41),9,MINT)
	draw_colored_polygon(PackedVector2Array([Vector2(238,top+34),Vector2(243,top+39),Vector2(238,top+44),Vector2(233,top+39)]),WARM)
	for i in range(T.PLAY_HEALTH):
		block(58+i*9,top+22,7,8,WARM if i<game.hero.health and i<3 else (MINT if i<game.hero.health else Color("#283b47")))
	text("×%d" % game.bank,Vector2(158,top+29),11,SOFT)
	block(58,top+33,92,4,Color("#383344"))
	block(58,top+33,game.focus*0.92,4,Color("#ffd78d") if game.focus >= T.FOCUS_COST else Color("#9279a8"))
	for seg in range(1,10):
		block(58+seg*9.2,top+32,1,6,Color("#151724b0"))
	draw_star(Vector2(191,top+15),6,.22,MINT)
	text("%d" % game.stars,Vector2(203,top+19),11,PAPER)
	if game.string_hits >= 3:
		text("%d CAD." % game.string_hits,Vector2(172,top+34),9,WARM)
		if game.string_hits >= 8:
			var rank := "S" if game.string_hits >= 20 else ("A" if game.string_hits >= 14 else "B")
			text("RANGO %s" % rank,Vector2(585,top+41),10,Color("#ffd78d"),true)
	text("PUNTOS",Vector2(445,top+13),10,SOFT)
	text("%08d" % game.score,Vector2(445,top+29),15,PAPER)
	text("SECTOR  %02d/04" % (game.stage+1),Vector2(547,top+13),10,SOFT)
	for i in range(4):
		block(549+i*19,top+22,16,5,MINT if i < game.wave else (WARM if i == game.wave and game.active else Color("#383340")))
	block(549,top+31,73,2,Color("#39333e"))
	block(549,top+31,73*clampf(game.hero.position.x/game.stage_width(),0,1),2,TEAL)
	text("%d%%" % int(100.0*clampf(game.hero.position.x/game.stage_width(),0,1)),Vector2(549,top+41),9,SOFT)
	for enemy in game.enemies:
		if enemy.role == "boss" and enemy.health > 0:
			block(232,top+8,191,27,Color("#1d2d3e"))
			text(game.BOSSES[game.stage],Vector2(240,top+19),9,WARM)
			if enemy.reinforced:
				text("FASE III" if enemy.eclipse_phase else "FASE II",Vector2(370,top+19),9,MINT)
			block(240,top+24,175,5,Color("#4f4047"))
			block(240,top+24,175.0*enemy.health/enemy.max_health,5,Color("#ffffff") if enemy.flash > 0 else (Color("#f67463") if enemy.reinforced else Color("#f39071")))
			block(326,top+25,1,3,Color("#243148"))
			block(298,top+24,1,5,Color("#243148"))
			block(356,top+24,1,5,Color("#ffd78d"))
			return
	center(game.NAMES[game.stage],325,top+23,13,MINT,true)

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
	if game.banner > 0:
		var boss: bool = game.active and game.wave == 3
		var title: String = game.BOSSES[game.stage] if boss else game.NAMES[game.stage]
		var label := "ALERTA" if boss else ("SECTOR %02d" % (game.stage+1))
		if boss:
			block(0,52,640,9,Color(0.02,0.02,0.05,0.88))
			block(0,305,640,9,Color(0.02,0.02,0.05,0.88))
		block(185,18,270,47,Color("#13263ae8"))
		block(185,18,270,2,WARM if boss else TEAL)
		center(label,320,33,9,WARM)
		center(title,320,55,20,PAPER,true)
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

	block(34, 50, 42, 2, WARM)
	text("SOMBRA", Vector2(32, 100), 56, PAPER, true)
	text("DEL ECLIPSE", Vector2(35, 139), 37, WARM, true)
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
	text("RÉCORD %08d" % game.best, Vector2(36, 301), 10, MINT)
	text("AUDIO %s" % ("NO" if game.muted or game.mute_lock else "SÍ"), Vector2(202, 301), 10, SOFT)

func draw_dialog(title: String,message: String,label: String,action: Callable) -> void:
	block(0,0,640,360,Color("#0a162bc0"))
	block(106,76,428,211,Color("#111f2af5"))
	outline(106,76,428,211,Color("#6b8590"))
	block(132,98,35,2,WARM)
	text(title,Vector2(132,129),27,PAPER,true)
	text(message,Vector2(133,152),11,SOFT)
	var terminal: bool = game.mode in ["win","over"]
	if terminal:
		text("Bajas %d    Secretos %d    Botín %d" % [game.stats.kills,game.stats.secrets,game.stats.loot],Vector2(133,175),11,MINT)
	var primary_y := 191.0 if terminal else 171.0
	button(Rect2(132,primary_y,376,32),label,action,true)
	if game.mode == "pause":
		button(Rect2(132,215,117,28),"Reiniciar",game.begin)
		button(Rect2(261,215,117,28),"Menú principal",game.to_title)
		button(Rect2(391,215,117,28),"Opciones",game.open_submenu.bind("options"))
		button(Rect2(132,252,376,24),"Controles",game.open_submenu.bind("controls"))
	elif terminal:
		button(Rect2(132,235,148,27),"Menú principal",game.to_title)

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
	block(0,0,640,360,Color("#101c28b0"))
	text("SECTORES", Vector2(28,48), 28, PAPER, true)
	button(Rect2(525,22,87,27), "Volver", game.to_title)
	for i in range(4):
		var cx := 28.0 + float(i % 2) * 296.0
		var cy := 66.0 + floorf(i / 2.0) * 130.0
		var card := Rect2(cx, cy, 288, 122)
		var hovering := card.has_point(pointer)
		var preview: Texture2D = SECTOR_ART[i][2]
		draw_texture_rect(preview, Rect2(cx,cy,288,98), false, Color.WHITE if hovering else Color("#e0e4e7"))
		block(cx,cy+98,288,24,Color("#263b46" if hovering else "#172733"))
		outline(cx,cy,288,122,WARM if hovering else Color("#78929d"))
		text(str(i+1), Vector2(cx+10,cy+114), 12, WARM, true)
		text(game.NAMES[i], Vector2(cx+32,cy+114), 12, PAPER, true)
		buttons[card] = game.begin_at.bind(i)
	text("1–4 Seleccionar   Esc Volver", Vector2(28,343), 10, SOFT)

func draw_options() -> void:
	draw_texture_rect(COVER, Rect2(0,0,640,360), false, Color("#4f5364"))
	block(0,0,640,360,Color("#101c28a8"))
	block(24,65,420,259,Color("#101c28ec"))
	outline(24,65,420,259,Color("#78929d"))
	text("OPCIONES", Vector2(28,48), 28, PAPER, true)
	button(Rect2(525,22,87,27), "Volver", game.close_submenu)
	var rates := "Sin límite" if game.fps_limit == 0 else "%d FPS" % game.fps_limit
	option_row(1, "Resolución de ventana", game.res_label(), game.cycle_resolution)
	option_row(2, "Límite de cuadros", rates, game.toggle_rate)
	option_row(3, "Calidad gráfica", ["Baja","Media","Alta"][game.quality], game.cycle_quality)
	option_row(4, "Volumen", "%+d dB" % int(game.mix_volume_db), game.cycle_volume)
	option_row(5, "Modo de pantalla", "Pantalla completa" if game.fullscreen else "Ventana", game.toggle_window)
	option_row(6, "Audio", "Silenciado" if game.muted or game.mute_lock else "Activo", game.toggle_sound)
	text("Esc Volver", Vector2(28,344), 10, SOFT)

func option_row(number: int, label: String, value: String, action: Callable) -> void:
	var y := 78.0 + (number - 1) * 38.0
	text(str(number), Vector2(40,y+18), 11, WARM, true)
	text(label, Vector2(59,y+18), 13, PAPER, true)
	button(Rect2(236,y,193,27), value, action)
	if number < 6:
		block(40,y+32,389,1,Color("#546b7588"))
