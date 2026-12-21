extends Node2D

# Retained drawing commands. Only the transforms change during a camera pan.
const HORIZON_BLEED := 16.0
const GLOW := [Color("#ffbf70"), Color("#f5e6a2"), Color("#7cd5ff"), Color("#ff9b46")]
const INK := [Color("#372537"), Color("#102736"), Color("#15162f"), Color("#231825")]
const DUST := [Color("#ffe8ad99"), Color("#ff9947cc"), Color("#a7dfff99"), Color("#ffae48d9")]
var horizon_bleed := Node2D.new()
var sky := Node2D.new()
var mid := Node2D.new()
var floor_layer := Node2D.new()
var light_layer := Node2D.new()
var near := Node2D.new()
var trim_cache := SubViewport.new()
var trim := Sprite2D.new()
var soft := GradientTexture2D.new()
var sector := 0
var art: Array
var detail := 2
var length := 0.0
var ratio := 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0,0.26,0.62,1.0])
	gradient.colors = PackedColorArray([Color.WHITE,Color(1,1,1,0.74),Color(1,1,1,0.19),Color(1,1,1,0)])
	soft.gradient = gradient
	soft.width = 128
	soft.height = 128
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5,0.5)
	soft.fill_to = Vector2(1.0,0.5)
	for layer in [horizon_bleed,sky,mid,floor_layer,light_layer]:
		add_child(layer)
	# Bake the long strip of pennants / leaves once, including the soft halo.
	trim_cache.size = Vector2i(4064,256)
	trim_cache.disable_3d = true
	trim_cache.transparent_bg = true
	trim_cache.render_target_update_mode = SubViewport.UPDATE_DISABLED
	trim_cache.gui_disable_input = true
	add_child(trim_cache)
	trim_cache.add_child(near)
	near.scale = Vector2(2,2)
	trim.texture = trim_cache.get_texture()
	trim.centered = false
	trim.scale = Vector2(0.5,0.5)
	add_child(trim)
	horizon_bleed.draw.connect(paint_horizon_bleed)
	sky.draw.connect(paint_sky)
	mid.draw.connect(paint_mid)
	floor_layer.draw.connect(paint_floor)
	light_layer.draw.connect(paint_light)
	near.draw.connect(paint_near)

func select(index: int, textures: Array, width: float, quality: int) -> void:
	sector = index
	art = textures
	length = width
	ratio = (float(art[3])-640.0)/(length-640.0)
	set_detail(quality)
	for layer in [horizon_bleed,sky,mid,floor_layer,light_layer,near]:
		layer.queue_redraw()

func set_detail(quality: int) -> void:
	detail = quality
	light_layer.visible = detail > 0
	near.queue_redraw()
	trim_cache.render_target_update_mode = SubViewport.UPDATE_ONCE

func dust_color() -> Color:
	return DUST[sector]

func scroll(origin: Vector2) -> void:
	horizon_bleed.position = -origin
	sky.position = Vector2(-origin.x*ratio,-origin.y*0.35)
	mid.position = Vector2(-origin.x*0.42,-origin.y*0.52)
	floor_layer.position = -origin
	light_layer.position = -origin
	trim.position = Vector2(-origin.x*0.63,-origin.y*0.72-2)

func paint_sky() -> void:
	var tex: Texture2D = art[0]
	var w := float(art[3]) + 8.0
	var h := w * tex.get_height() / maxf(1.0, float(tex.get_width()))
	# Anchor to horizon to avoid squashing (source of flat/blocky look).
	var top := 156.0 - h
	sky.draw_texture_rect(tex, Rect2(-4, top, w, h), false)
	# Distant silhouettes for depth (kept subtle; panorama carries detail).
	var col := Color(0.05,0.06,0.10,0.18)
	if sector == 0: col = Color(0.16,0.10,0.08,0.14)
	if sector == 1: col = Color(0.05,0.10,0.06,0.16)
	if sector == 2: col = Color(0.06,0.08,0.16,0.18)
	if sector == 3: col = Color(0.12,0.07,0.16,0.16)
	for i in range(18):
		var x := i * 240.0
		var sh := 28.0 + fmod(i*37.0, 34.0)
		var sw := 180.0 + fmod(i*53.0, 80.0)
		sky.draw_colored_polygon(PackedVector2Array([Vector2(x,150),Vector2(x+sw*0.3,150-sh),Vector2(x+sw*0.7,150-sh*0.6),Vector2(x+sw,150)]), col)

func paint_horizon_bleed() -> void:
	# Behind the panorama: only the gap opened by different vertical speeds is visible.
	paint_floor_tiles(horizon_bleed, true)
	horizon_bleed.draw_rect(Rect2(-6, 156.0-HORIZON_BLEED, length+12, HORIZON_BLEED), Color(INK[sector],0.26))

func paint_floor_tiles(layer: Node2D, bleed: bool) -> void:
	var tex: Texture2D = art[1]
	var x := -6.0
	var widths := [548.0,614.0,492.0,583.0,522.0]
	var tint: Color = [Color("#eee4e4"), Color("#dfeae2"), Color("#dbe4f9"), Color("#ede0df")][sector]
	var tile := 0
	while x < length+6:
		var w: float = widths[tile%widths.size()]
		if bleed:
			layer.draw_texture_rect_region(tex, Rect2(x,156.0-HORIZON_BLEED,w+0.25,HORIZON_BLEED),
				Rect2(0,0,tex.get_width(),1), tint)
		else:
			layer.draw_texture_rect(tex,Rect2(x,156,w+0.25,164),false,tint)
		x += w
		tile += 1

func paint_floor() -> void:
	paint_floor_tiles(floor_layer, false)

	var rng := RandomNumberGenerator.new()
	rng.seed = 1200 + sector
	# Material pass: seams, wet sheen and reflected accents per sector.
	if sector == 2:
		for i in range(0, int(length), 96):
			floor_layer.draw_line(Vector2(i,160),Vector2(i+34,300),Color("#8fb4e8",0.05),1.0)
		for i in range(26):
			var px := rng.randf_range(0,length)
			var py := rng.randf_range(190,292)
			floor_layer.draw_texture_rect(soft,Rect2(px,py,rng.randf_range(40,110),10),false,Color("#9fc8ff",0.06))
	elif sector == 0:
		for i in range(0, int(length), 128):
			floor_layer.draw_line(Vector2(i,162),Vector2(i+52,300),Color("#c89a68",0.05),1.0)
		for i in range(20):
			var px := rng.randf_range(0,length)
			floor_layer.draw_rect(Rect2(px, rng.randf_range(176,292), rng.randf_range(20,70), 1), Color("#ffe0b0",0.05))
	elif sector == 1:
		for i in range(34):
			var px := rng.randf_range(0,length)
			var py := rng.randf_range(170,296)
			floor_layer.draw_line(Vector2(px,py),Vector2(px+rng.randf_range(6,26),py+rng.randf_range(-3,3)),Color("#a8c890",0.05),1.0)
	else:
		for i in range(24):
			var px := rng.randf_range(0,length)
			var py := rng.randf_range(170,296)
			floor_layer.draw_rect(Rect2(px,py,rng.randf_range(18,60),1),Color("#e8d8c8",0.05))

	# A soft contact band along the horizon anchors the walkable plane.
	band(floor_layer,156,17,Color(INK[sector],0.26),Color(INK[sector],0))
	band(floor_layer,258,62,Color(INK[sector],0),Color(INK[sector],0.36))
	# Stage-specific ground marks.
	for i in range(55):
		var px := rng.randf_range(0,length)
		var py := rng.randf_range(172,292)
		if sector == 2:
			floor_layer.draw_line(Vector2(px,py), Vector2(px+ rng.randf_range(20,60), py), Color("#b9d7ff",0.06), 1.0)
		elif sector == 1:
			floor_layer.draw_line(Vector2(px,py), Vector2(px+2,py- rng.randf_range(4,10)), Color("#7ea06a",0.10), 1.0)
		elif sector == 3:
			floor_layer.draw_rect(Rect2(px,py, rng.randf_range(8,18), 1.0), Color("#d8c9b8",0.05))
		else:
			floor_layer.draw_rect(Rect2(px,py, rng.randf_range(6,14), 1.0), Color("#d8c09a",0.04))

func band(layer: Node2D, y: float, h: float, a: Color, b: Color) -> void:
	layer.draw_polygon(PackedVector2Array([Vector2(-6,y),Vector2(length+6,y),
		Vector2(length+6,y+h),Vector2(-6,y+h)]),PackedColorArray([a,a,b,b]))

func paint_light() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 491+sector
	var warm: Color = GLOW[sector]
	# Stage-specific celestial glow.
	if sector == 0:
		light_layer.draw_texture_rect(soft,Rect2(760,10,220,140),false,Color("#ffcc88",0.18))
	elif sector == 1:
		light_layer.draw_texture_rect(soft,Rect2(520,-10,260,180),false,Color("#9adf9a",0.10))
	elif sector == 2:
		light_layer.draw_texture_rect(soft,Rect2(420,-20,320,180),false,Color("#8fb7ff",0.10))
	else:
		light_layer.draw_texture_rect(soft,Rect2(620,-10,260,180),false,Color("#d7b6ff",0.16))
	var x := 102.0
	while x < length+110:
		var span := rng.randf_range(88,175)
		var slope := -0.42 if sector < 2 else 0.17
		var tint := Color(warm,0.18 if sector < 2 else 0.22)
		light_layer.draw_set_transform_matrix(Transform2D(Vector2.RIGHT,Vector2(slope,1),Vector2(x,176)))
		light_layer.draw_texture_rect(soft,Rect2(-span,-258,span*2,413),false,tint)
		light_layer.draw_set_transform(Vector2.ZERO)
		if sector == 2 or sector == 3:
			var reflection := Color(warm,0.14)
			light_layer.draw_texture_rect(soft,Rect2(x-36,112,72,175),false,reflection)
			for i in 18:
				var y := rng.randf_range(158,258)
				var w := rng.randf_range(3,21)
				light_layer.draw_rect(Rect2(x+rng.randf_range(-16,17)-w/2,y,w,0.7),Color(warm,rng.randf_range(0.04,0.16)))
		x += rng.randf_range(279,449)
	# Sun through the canopy, reflected on stone. Bake gradients with the stage.
	if sector in [0,1]:
		for i in range(10):
			var origin := Vector2(124+i*296,-12)
			var ink := Color(warm,0.085 if sector == 1 else 0.055)
			for j in 3:
				var ray := origin+Vector2(j*22+rng.randf_range(-7,7),0)
				var foot := ray+Vector2(-112,260)
				var w := rng.randf_range(6,22)
				light_layer.draw_polygon(PackedVector2Array([ray,ray+Vector2(w,0),foot+Vector2(w*1.6,0),foot]),PackedColorArray([ink,ink,Color(warm,0),Color(warm,0)]))
			if sector == 1:
				for j in 8:
					var leaf := origin+Vector2(rng.randf_range(-180,22),rng.randf_range(182,305))
					light_layer.draw_texture_rect(soft,Rect2(leaf,Vector2(72,20)),false,Color(warm,0.15))
	elif sector == 3:
		for gate in preload("res://src/routes.gd").GATES[3]:
			var at := Vector2(gate+70,235)
			light_layer.draw_set_transform(at,0,Vector2(1,0.42))
			for r in [78,84,93]:
				light_layer.draw_arc(Vector2.ZERO,r,0,TAU,64,Color(warm,0.33),1.6,true)
			for j in 16:
				var axis := Vector2.from_angle(j*TAU/16)
				light_layer.draw_line(axis*54,axis*78,Color(warm,0.32),2,true)
			light_layer.draw_set_transform(Vector2.ZERO)
	# Low fog bands.
	for i in range(8):
		var fx := i * 420.0
		var fy := 126.0 + (i % 4) * 8.0
		var fc := Color("#c8d8d8",0.06) if sector != 1 else Color("#b7d0a8",0.06)
		if sector == 2: fc = Color("#9fb8e8",0.07)
		if sector == 3: fc = Color("#d0b8e8",0.06)
		light_layer.draw_texture_rect(soft,Rect2(fx,fy,460,78),false,fc)
	# horizon depth haze
	var haze := Color("#90a8c8",0.10) if sector == 2 else (Color("#c8a888",0.08) if sector == 0 else Color("#a8c0a0",0.07))
	light_layer.draw_texture_rect(soft,Rect2(-20,108,length+40,70),false,haze)

func paint_near() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 822+sector
	var ink: Color = INK[sector]
	var x := -38.0
	while x < length*0.63+280:
		var width := rng.randf_range(280,443)
		if sector == 1:
			branch(x,rng,ink)
		else:
			var sag := rng.randf_range(15,37)
			var line := PackedVector2Array()
			for i in range(25):
				var t := i/24.0
				line.append(Vector2(x+width*t,-9+sag*4*t*(1.0-t)))
			near.draw_polyline(line,ink,2.2,true)
			for i in [5,19]:
				var p := line[i]
				var drop := rng.randf_range(17,44)
				near.draw_line(p,p+Vector2(0,drop),ink,1.6,true)
				lamp(p+Vector2(0,drop),ink)
			for i in range(8,17,2):
				var p := line[i]
				if sector == 0:
					var col := Color("#b6422d") if i%4 else Color("#305063")
					near.draw_colored_polygon(PackedVector2Array([p,p+Vector2(10,0),p+Vector2(8,16)]),col)
					near.draw_line(p+Vector2(4,3),p+Vector2(8,3),Color("#e6a158"),1.2)
					# hanging rope + small charm
					if i % 6 == 2:
						near.draw_line(p+Vector2(5,0), p+Vector2(5,24), Color("#8a6a4a"), 1.0)
						near.draw_circle(p+Vector2(5,26), 2.2, Color("#d8b06a"))
				elif sector == 2:
					near.draw_line(p,p+Vector2(-3,8),Color("#37273e"),3)
					# storm chains / wet banners
					if i % 4 == 0:
						near.draw_line(p+Vector2(-1,0), p+Vector2(-1,22), Color("#6a7088"), 1.0)
						near.draw_colored_polygon(PackedVector2Array([p+Vector2(-6,10),p+Vector2(4,10),p+Vector2(2,28),p+Vector2(-4,28)]), Color("#3a4566",0.85))
				elif sector == 3:
					# shrine paper strips
					if i % 4 == 2:
						for k in range(3):
							var px := p.x + k*5
							near.draw_line(Vector2(px,p.y), Vector2(px,p.y+10+k%2*3), Color("#d8d2c8"), 1.0)
							near.draw_rect(Rect2(px-1,p.y+10+k%2*3,3,6), Color("#efe8da"))
		# stage-specific foreground accents
		if sector == 1:
			# faint hanging moss
			for m in range(3):
				var mp := Vector2(x + 60 + m*55, -6)
				near.draw_line(mp, mp+Vector2(0, 14+m*3), Color("#5a6a3a",0.7), 1.0)
		x += width

func lamp(p: Vector2, ink: Color) -> void:
	var light: Color = GLOW[sector]
	near.draw_set_transform(p)
	if detail > 0:
		near.draw_texture_rect(soft,Rect2(-40,-42,80,92),false,Color(light,0.32))
	near.draw_rect(Rect2(-2,19,4,5),ink)
	near.draw_line(Vector2(0,24),Vector2(0,29),Color("#c85e32"),2)
	near.draw_rect(Rect2(-9,-1,18,23),ink)
	near.draw_rect(Rect2(-7,1,14,18),Color("#a83928") if sector != 2 else Color("#315579"))
	near.draw_rect(Rect2(-5,1,10,18),light)
	near.draw_rect(Rect2(-3,2,5,16),Color("#fff2bd"))
	for y in [4,9,14]:
		near.draw_rect(Rect2(-8,y,16,1),Color(ink,0.37))
	near.draw_colored_polygon(PackedVector2Array([Vector2(-13,0),Vector2(-5,-5),Vector2(5,-5),Vector2(13,0)]),ink)
	near.draw_rect(Rect2(-10,20,20,2),ink)
	near.draw_rect(Rect2(-10,-1,20,1),Color("#b07d58"))
	if detail == 2:
		near.draw_texture_rect(soft,Rect2(-18,-9,36,36),false,Color(light,0.45))
	near.draw_set_transform(Vector2.ZERO)

func branch(x: float, rng: RandomNumberGenerator, ink: Color) -> void:
	var start := Vector2(x,-14)
	var tip := start+Vector2(167,48)
	near.draw_colored_polygon(PackedVector2Array([start,tip,start+Vector2(0,15)]),ink)
	for i in range(13):
		var p := start.lerp(tip,rng.randf())
		var end := p+Vector2(rng.randf_range(12,63),rng.randf_range(-22,26))
		near.draw_line(p,end,ink,1.5,true)
		for j in range(5):
			var mid := end+Vector2(rng.randf_range(-13,10),rng.randf_range(-5,5))
			var d := Vector2.from_angle(rng.randf_range(-0.6,1.1))*rng.randf_range(12,28)
			var w := d.orthogonal()*0.17
			var col := ink.lerp(Color("#475130"),rng.randf_range(0,0.78))
			near.draw_colored_polygon(PackedVector2Array([mid,mid+d*0.5+w,mid+d,mid+d*0.45-w]),col)


func paint_mid() -> void:
	# Atmospheric distant ridge: soft, low-contrast depth between sky and floor.
	var rng := RandomNumberGenerator.new()
	rng.seed = 3100 + sector
	var col: Color = [Color("#3a2a24"),Color("#12261d"),Color("#141a30"),Color("#241a2a")][sector]
	col.a = 0.10 if sector == 0 else 0.14
	var x := -40.0
	while x < length*0.5+360.0:
		var w := rng.randf_range(130,240)
		var h := rng.randf_range(10,30) if sector == 0 else rng.randf_range(12,42)
		mid.draw_colored_polygon(PackedVector2Array([
			Vector2(x,156),Vector2(x+w*0.25,156-h),Vector2(x+w*0.55,156-h*0.68),
			Vector2(x+w*0.82,156-h*0.92),Vector2(x+w,156)]), col)
		if sector == 2 or sector == 3:
			var sx := x + w*rng.randf_range(0.2,0.8)
			mid.draw_line(Vector2(sx,156),Vector2(sx,156-h-rng.randf_range(10,24)),Color(col,0.35),1.5)
		x += w*0.78 + rng.randf_range(28,80)
