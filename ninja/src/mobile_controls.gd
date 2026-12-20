extends Node2D
## Mobile-only, simultaneous touch controls. Coordinates match the 640×360 UI.

const BASE := Color("#142334")
const RIM := Color("#c1dce2")
const WHITE := Color("#fff7e1")
const FACES := {
	"jump": ["A", Color("#ef8578")],
	"attack": ["B", Color("#ffd883")],
	"shuriken": ["X", Color("#81bbfb")],
	"dodge": ["Y", Color("#90d9b3")],
}
const DEADZONE := 0.20

var game
var browser: JavaScriptObject
var direction := Vector2.ZERO
var running := 0
var is_portrait := false
var portrait_dock_top := -1.0
var portrait_arena_h := 360.0
var shown_mode := ""
var stick := Vector2(82, 242)
var pad_radius := 64.0
var face_radius := 30.0
var face_hit := 40.0
var face_centers := {}
var start_box := Rect2(12, 8, 74, 35)
var pause_box := Rect2(554, 8, 74, 35)
var system_touch := -1
var system_action := ""
var system_mode := ""
var technique_box := Rect2(26, 139, 108, 34)
var pickup_box := Rect2(265, 270, 110, 36)
var stick_id := -1
var thumb := Vector2.ZERO
var held := {}
var menu_touch := -1
var menu_mode := ""
var menu_box := Rect2()
var last_tap := 0
var last_tap_ms := -1000
var axis := 0
var pickup_visible := false
var technique_ready := false
var behind_stick := false
var behind_buttons := false

static func mobile_device() -> bool:
	if OS.has_feature("android") or OS.has_feature("ios"):
		return true
	if not OS.has_feature("web"):
		return false
	var nav := JavaScriptBridge.get_interface("navigator")
	if nav == null:
		return false
	var ua := str(nav.userAgent).to_lower()
	return (ua.contains("android") or ua.contains("iphone") or ua.contains("ipad") or ua.contains("ipod")
		or (str(nav.platform) == "MacIntel" and float(nav.maxTouchPoints) > 1.0))

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if OS.has_feature("web"):
		browser = JavaScriptBridge.get_interface("window")
	get_viewport().size_changed.connect(refresh_layout)
	refresh_layout()

func refresh_layout() -> void:
	var viewport := get_viewport_rect().size
	var next_portrait := float(browser.innerHeight) > float(browser.innerWidth) if browser != null else viewport.y > viewport.x
	if next_portrait != is_portrait:
		reset_touch()
	is_portrait = next_portrait
	stick = Vector2(84, 239) if is_portrait else Vector2(75, 245)
	pad_radius = 70.0 if is_portrait else 57.0
	face_radius = 32.0 if is_portrait else 25.0
	face_hit = 42.0 if is_portrait else 32.0
	var center := Vector2(537, 215) if is_portrait else Vector2(547, 230)
	var step := 62.0 if is_portrait else 49.0
	face_centers = {
		"jump": center + Vector2(step, 0),
		"attack": center + Vector2(0, step),
		"shuriken": center - Vector2(0, step),
		"dodge": center - Vector2(step, 0),
	}
	technique_box = Rect2(stick.x - 54.0, stick.y - pad_radius - 36.0, 108.0, 34.0)
	start_box = Rect2(12, 8, 74, 35)
	var pause_x := 437.0 if game.mode in ["options", "controls", "sectors"] else 554.0
	pause_box = Rect2(pause_x, 8, 74, 35)
	pickup_box = Rect2(265, 270, 110, 36)
	if portrait_dock_top >= 0.0:
		var h := portrait_dock_top + portrait_arena_h
		stick = Vector2(122, h + 149)
		pad_radius = 79.0
		face_radius = 38.0
		face_hit = 47.0
		center = Vector2(496, h + 145)
		face_centers = {
			"jump": center + Vector2(69, 0),
			"attack": center + Vector2(0, 69),
			"shuriken": center - Vector2(0, 69),
			"dodge": center - Vector2(69, 0),
		}
		technique_box = Rect2(61, h + 19, 122, 39)
		pickup_box = Rect2(260, h + 224, 120, 40)
		start_box = Rect2(241, h + 49, 126, 55)
		pause_box = Rect2(241, h + 118, 126, 55)
	queue_redraw()

func set_portrait_dock(top: float, arena_h: float = 360.0) -> void:
	if portrait_dock_top != top or portrait_arena_h != arena_h:
		portrait_dock_top = top
		portrait_arena_h = arena_h
		reset_touch()
		refresh_layout()

func _process(_delta: float) -> void:
	var playing: bool = game.mode == "play"
	if shown_mode != game.mode:
		shown_mode = game.mode
		reset_touch()
		refresh_layout()
	# Keep the hit regions stable while the hero crosses a touch overlay.
	var x: float = game.hero.position.x-game.render_origin.x if playing else 320.0
	var overlap_left := not is_portrait and x < 156
	var overlap_right := not is_portrait and x > 448
	if overlap_left != behind_stick or overlap_right != behind_buttons:
		behind_stick = overlap_left
		behind_buttons = overlap_right
		queue_redraw()
	var new_pickup: bool = playing and can_pick_up()
	var new_technique: bool = playing and game.focus >= game.T.FOCUS_COST
	if new_pickup != pickup_visible or new_technique != technique_ready:
		pickup_visible = new_pickup
		technique_ready = new_technique
		queue_redraw()

func can_pick_up() -> bool:
	for pack in game.loot:
		if game.pickup_hint(pack) == "RECOGER":
			return true
	return false

func reset_touch() -> void:
	stick_id = -1
	thumb = Vector2.ZERO
	direction = Vector2.ZERO
	running = 0
	axis = 0
	last_tap = 0
	last_tap_ms = -1000
	held.clear()
	system_touch = -1
	system_action = ""
	system_mode = ""
	menu_touch = -1
	menu_mode = ""
	queue_redraw()

func set_stick(point: Vector2) -> void:
	var ratio := (point - stick) / (pad_radius * 0.60)
	thumb = ratio.limit_length(1.0)
	var length := thumb.length()
	direction = Vector2.ZERO if length < DEADZONE else thumb.normalized() * clampf((length - DEADZONE) / (1.0 - DEADZONE), 0, 1)
	var previous := axis
	axis = int(signf(direction.x)) if absf(direction.x) > 0.45 else 0
	if previous != axis:
		running = 0
		if axis != 0:
			var now := Time.get_ticks_msec()
			if axis == last_tap and now - last_tap_ms <= game.T.RUN_TAP_MS:
				running = axis
			last_tap = axis
			last_tap_ms = now
	queue_redraw()

func end_touch(index: int) -> void:
	if index == stick_id:
		stick_id = -1
		set_stick(stick)
	if held.erase(index):
		queue_redraw()

func handle_event(event: InputEvent) -> bool:
	if event is InputEventScreenDrag:
		if event.index == stick_id and game.mode == "play":
			set_stick(event.position)
		return true
	if not event is InputEventScreenTouch:
		return false
	if _handle_system_touch(event):
		return true
	if game.mode != "play":
		_handle_menu_touch(event)
		return true
	if not event.pressed or event.canceled:
		end_touch(event.index)
		return true
	var p: Vector2 = event.position
	if stick_id == -1 and p.distance_to(stick) <= pad_radius + 8.0:
		stick_id = event.index
		set_stick(p)
		return true
	if technique_box.has_point(p):
		held[event.index] = "special"
		game.actions.append("special")
		queue_redraw()
		return true
	if pickup_visible and pickup_box.has_point(p):
		held[event.index] = "pickup"
		game.actions.append("pickup")
		queue_redraw()
		return true
	var chosen := ""
	var distance := face_hit
	for action in face_centers:
		var candidate := p.distance_to(face_centers[action])
		if candidate <= distance:
			chosen = action
			distance = candidate
	if not chosen.is_empty():
		if not held.values().has(chosen):
			game.actions.append(chosen)
		held[event.index] = chosen
		queue_redraw()
	return true

func _system_enabled(action: String) -> bool:
	if action == "pause":
		return game.mode in ["play", "pause"]
	return game.mode in ["title", "pause", "clear", "over", "win"]

func _handle_system_touch(event: InputEventScreenTouch) -> bool:
	if event.index == system_touch and (not event.pressed or event.canceled):
		var action := system_action
		var box := start_box if action == "start" else pause_box
		var activate: bool = (not event.canceled and system_mode == game.mode
			and box.grow(4).has_point(event.position) and _system_enabled(action))
		system_touch = -1
		system_action = ""
		queue_redraw()
		if activate:
			if action == "pause" or game.mode == "pause":
				game.pause()
			elif game.mode == "clear":
				game.next_stage()
			else:
				game.begin()
		return true
	if event.pressed and not event.canceled and system_touch == -1:
		var action := ""
		if start_box.grow(4).has_point(event.position):
			action = "start"
		elif pause_box.grow(4).has_point(event.position):
			action = "pause"
		if not action.is_empty():
			if _system_enabled(action):
				system_touch = event.index
				system_action = action
				system_mode = game.mode
				queue_redraw()
				return true
			# Inactive badges don't swallow taps intended for the menu.
	return false

func _handle_menu_touch(event: InputEventScreenTouch) -> void:
	var source = game.view
	if not is_instance_valid(source) or source.button_mode != game.mode:
		return
	var local := (source.make_input_local(event) as InputEventScreenTouch).position
	if event.pressed and not event.canceled and menu_touch == -1:
		for box in source.buttons:
			if box.has_point(local):
				menu_touch = event.index
				menu_mode = game.mode
				menu_box = box
				return
	elif (not event.pressed or event.canceled) and event.index == menu_touch:
		menu_touch = -1
		if not event.canceled and game.mode == menu_mode and menu_box.has_point(local) and source.buttons.has(menu_box):
			source.menu_focus = -1
			source.buttons[menu_box].call()

func _draw() -> void:
	if portrait_dock_top >= 0.0:
		var start := portrait_dock_top + portrait_arena_h
		draw_rect(Rect2(12, start + 9, 616, 272), Color("#101e2e"))
		draw_rect(Rect2(12, start + 9, 616, 272), Color("#2a4459"), false, 2.0)
		draw_line(Vector2(320, start + 25), Vector2(320, start + 218), Color("#294459"), 2.0)
	var playing: bool = game.mode == "play"
	var control_alpha := 1.0 if playing or portrait_dock_top >= 0.0 else 0.49
	var stick_alpha := control_alpha * (0.36 if behind_stick else 1.0)
	var button_alpha := control_alpha * (0.53 if behind_buttons else 1.0)
	var rim := Color(RIM, 0.63 * control_alpha)
	draw_circle(stick,pad_radius,Color(BASE,0.62 * stick_alpha),true,-1,true)
	draw_arc(stick,pad_radius,0,TAU,48,rim,2.5,true)
	draw_arc(stick,pad_radius * 0.65,0,TAU,36,Color(RIM,0.25 * control_alpha),1.25,true)
	for v in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
		var a: Vector2 = stick + v * (pad_radius - 10.0)
		draw_polyline(PackedVector2Array([a-v*7.0-v.orthogonal()*6.0,a,a-v*7.0+v.orthogonal()*6.0]),rim,2.0,true)
	var nub := stick + thumb * pad_radius * 0.60
	draw_circle(nub,pad_radius*0.34,Color(RIM,(0.83 if stick_id >= 0 else 0.39) * stick_alpha),true,-1,true)
	draw_arc(nub,pad_radius*0.34,0,TAU,24,rim,2.25,true)
	for action in face_centers:
		var center: Vector2 = face_centers[action]
		var face: Array = FACES[action]
		var accent: Color = face[1]
		var down := held.values().has(action)
		draw_circle(center,face_radius,Color(accent,0.86) if down else Color(BASE,0.68 * button_alpha),true,-1,true)
		draw_arc(center,face_radius,0,TAU,40,Color(accent,0.92 * control_alpha),2.75,true)
		badge_text(str(face[0]),center,31 if is_portrait else 26,BASE if down else Color(accent, control_alpha))
	if playing:
		badge(technique_box,"TÉCNICA",Color("#f7cb83") if technique_ready else Color("#c6ccb8"),"special",16,0.55 if behind_stick and not technique_ready else 1.0)
	if pickup_visible:
		badge(pickup_box,"RECOGER",Color("#a0e6cb"),"pickup",16)
	var system_size := 22 if portrait_dock_top >= 0.0 else 15
	badge(start_box, "START", Color("#ffd883"), "start", system_size, 1.0 if _system_enabled("start") else 0.59)
	badge(pause_box, "PAUSA", WHITE, "pause", system_size, 1.0 if _system_enabled("pause") else 0.59)

func badge(box: Rect2, caption: String, accent: Color, action: String, size: int, alpha: float = 1.0) -> void:
	var down := held.values().has(action) or system_action == action
	draw_rect(box,Color(accent,0.85) if down else Color(BASE,0.73 * alpha))
	draw_rect(box,Color(accent,0.78 * alpha),false,1.6)
	if not caption.is_empty():
		badge_text(caption,box.get_center(),size,BASE if down else Color(accent, alpha))

func badge_text(caption: String, center: Vector2, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	var middle := (font.get_ascent(size) - font.get_descent(size)) * 0.5
	draw_string(font,center+Vector2(-width*0.5,middle),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)
