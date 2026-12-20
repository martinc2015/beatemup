extends RefCounted

# Each route shares a world-coordinate floor. Side paths loop back into arenas.
const WIDTHS = [2630.0,2780.0,2580.0,2780.0]
const GATES = [
	[225.0,704.0,1300.0,1930.0],
	[239.0,802.0,1418.0,2128.0],
	[231.0,786.0,1398.0,1990.0],
	[249.0,822.0,1470.0,2166.0],
]
# Rectangles are in the contact plane. Tall objects always block movement.
const PROPS = [
	[[558,208,53,43,false],[1018,159,63,52,true],[1145,264,35,42,false],[1635,236,59,36,true],[2260,168,59,38,false]],
	[[535,186,46,72,true],[1090,253,65,44,false],[1190,173,60,48,false],[1712,217,57,32,true],[2450,264,58,42,false]],
	[[571,259,64,42,true],[1105,186,45,44,false],[1220,264,66,38,false],[1680,157,55,52,true],[2265,211,44,39,false]],
	[[604,183,49,70,true],[1050,267,80,30,true],[1233,192,43,29,false],[1740,236,69,34,true],[2473,157,63,38,false]],
]
# Elevated bridges with stair approaches, or a slow shuttle that moves in depth.
const PLATFORMS = [
	[[937,170,251,63,24,false],[1650,161,212,60,30,false]],
	[[1080,157,253,56,29,false],[1664,230,127,46,34,true]],
	[[923,160,272,66,34,false],[1570,245,182,48,38,true]],
	[[1026,162,228,65,33,false],[1610,250,158,49,42,true]],
]
const SECRETS = [Vector2(1130,187),Vector2(1214,180),Vector2(1087,190),Vector2(1170,184)]
const SALT_RELIC := Vector2(1765,190)
const SALT_RUNNER_ENTRANCE := Vector2(874, 246)
const TRAPS = [
	[[918,256,"dart"],[1720,181,"fire"],[1360,224,"spark"]],
	[[1016,221,"dart"],[1611,196,"thorn"],[1812,270,"thorn"],[1320,246,"fire"]],
	[[875,234,"spark"],[1260,282,"spark"],[1732,226,"dart"],[2060,196,"thorn"]],
	[[986,240,"fire"],[1675,196,"thorn"],[2018,260,"fire"],[1320,228,"spark"]],
]


static func deck(spec: Array, clock: float) -> Rect2:
	var shift := sin(clock*0.93)*34.0 if spec[5] else 0.0
	return Rect2(spec[0],spec[1]+shift,spec[2],spec[3])


static func height_at(zone: int, p: Vector2, clock: float) -> float:
	for spec in PLATFORMS[zone]:
		var rect := deck(spec,clock)
		if rect.has_point(p):
			var ramp := minf(p.x-rect.position.x,rect.end.x-p.x)
			var side := minf(p.y-rect.position.y,rect.end.y-p.y)
			return spec[4]*minf(smoothstep(0,39,ramp),smoothstep(0,14,side))
	return 0.0
