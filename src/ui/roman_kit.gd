extends "res://src/ui/colony_mesh.gd"
## Architectural kit with a local origin at the center of each lot.
const RED := Color("a4472c")
const WOOD := Color("d9af89")
const DARK := Color("372b21")
const CLAY := Color("cb7440")
const LINEN := Color("f2ddab")
const CREAM := Color("f5ead1")


func roof(p: Vector3, width: float, depth: float, rise: float, tint := Color.WHITE) -> void:
	var ridge := p + Y * rise
	var x := X * (width * 0.5 + 0.3)
	for sign_z: int in [-1,1]:
		var z := Z * sign_z * (depth * 0.5 + 0.34)
		quad(p-x+z, p+x+z, ridge+x, ridge-x, TILE, tint, 1.9)
		box(p+z-Y*0.15, Vector3(width+0.65,0.15,0.12), OAK)
		# The short exposed rafters support the overhang.
		for i in ceili(width / 0.44):
			var q := p+z+X*(i*0.44-width*0.5)
			beam(q-Y*0.11, q-z.normalized()*0.38-Y*0.11, 0.115, WOOD)
	for sign_x: int in [-1,1]:
		var side := X * sign_x * width * 0.5
		var half := Z * depth * 0.5
		quad(p+side-half, p+side+half, ridge+side, ridge+side, PLASTER)
		for s: int in [-1,1]:
			beam(p+x*sign_x+(half+Z*0.34)*s, ridge+x*sign_x, 0.16, WOOD)
	for i in ceili((width+0.6)/0.53):
		var cap := ridge-X*(width*0.5)+X*i*0.53
		box(cap-Y*0.06,Vector3(0.51,0.17,0.28),TILE,tint)
		box(cap+Y*0.10,Vector3(0.51,0.065,0.16),SOLID,CLAY*tint)


func room(p: Vector3, width: float, depth: float, height: float, tint: Color, door := true) -> void:
	box(p, Vector3(width,height,depth), PLASTER, tint)
	box(p, Vector3(width+0.13,0.6,depth+0.13), STONE, Color("c9b59d"))
	box(p+Y*0.6, Vector3(width+0.045,0.26,depth+0.045), SOLID, RED * tint)
	var front := p + Z*(depth*0.5+0.08)
	if door:
		box(front, Vector3(1.26,2.18,0.11), SOLID, DARK)
		box(front+Z*0.075, Vector3(1.04,2.04,0.06), OAK, WOOD)
		for h in [0.35,1.66]:
			box(front+Z*0.13+Y*h, Vector3(1.06,0.09,0.06), OAK)
		box(front+Y*2.12, Vector3(1.52,0.16,0.25), OAK)
		box(front+Z*0.27, Vector3(1.55,0.15,0.55), STONE)
	for i: int in [-1,1]:
		var sill := front+X*i*(width*0.5-0.93)+Y*1.28
		box(sill, Vector3(0.68,0.88,0.07), SOLID, DARK)
		box(sill-Y*0.1, Vector3(0.88,0.14,0.24), STONE)
		box(sill+X*0.39, Vector3(0.3,0.84,0.1), OAK)
		var side := p+X*i*(width*0.5+0.04)+Y*1.55
		box(side, Vector3(0.11,0.6,0.85), SOLID, DARK)
		box(side+Y*0.6, Vector3(0.21,0.12,1.03), OAK)
	roof(p+Y*height, width, depth, depth*0.28, tint)


func vessel(p: Vector3, scale := 1.0) -> void:
	cylinder(p, 0.16*scale, 0.33*scale, 0.56*scale, CLAY)
	cylinder(p+Y*0.56*scale, 0.33*scale, 0.115*scale, 0.19*scale, CLAY)
	cylinder(p+Y*0.75*scale, 0.115*scale, 0.106*scale, 0.17*scale, RED)
	cylinder(p+Y*0.92*scale, 0.14*scale, 0.14*scale, 0.05*scale, CLAY)
	cylinder(p+Y*0.972*scale, 0.09*scale, 0.09*scale, 0.005, DARK)
	for s: int in [-1,1]:
		beam(p+(X*0.28*s+Y*0.62)*scale, p+(X*0.13*s+Y*0.87)*scale, 0.055, RED)


func cistern(p: Vector3) -> void:
	cylinder(p, 0.94, 0.94, 0.87, CREAM, 18, STONE)
	cylinder(p+Y*0.87, 0.99, 0.99, 0.16, CREAM, 18, STONE)
	cylinder(p+Y*1.035, 0.76, 0.76, 0.01, Color("243937"), 18)
	vessel(p+X*1.27, 0.76)


func stall(p: Vector3, shade: Color) -> void:
	for x in [-1.64,1.64]:
		for z in [-1.1,1.1]:
			box(p+X*x+Z*z, Vector3(0.11,2.25-z*0.22,0.11), OAK)
	for i in 6:
		var a := p+X*(i*0.6-1.8)
		var b := a+X*0.6
		var color := shade if i%2 else LINEN
		quad(a+Z*1.25+Y*2, b+Z*1.25+Y*2, b-Z*1.25+Y*2.54, a-Z*1.25+Y*2.54, SOLID, color)
		quad(a+Z*1.25+Y*1.81,b+Z*1.25+Y*1.81,b+Z*1.25+Y*2,a+Z*1.25+Y*2,SOLID,color)
	box(p+Z*0.62, Vector3(3.1,0.75,0.86), OAK)
	for i in 9:
		cylinder(p+Z*0.62+X*(i*0.32-1.28)+Y*0.75, 0.14, 0.11, 0.16, [CLAY,LINEN,RED][i%3], 6)


func forum() -> void:
	plane(Y*0.035, 19.6, 18.2, PAVING, CREAM)
	var p := Z * -3.4
	for i in 6:
		box(p+Y*i*0.19, Vector3(12.8-i*0.48,0.2,10.8-i*0.55), STONE, CREAM)
	box(p+Y*1.15-Z*1.26, Vector3(9.6,4.4,5.1), PLASTER)
	box(p+Y*1.15-Z*1.26, Vector3(9.66,1.27,5.15), SOLID, RED)
	box(p+Y*1.15+Z*1.35, Vector3(2.35,3.52,0.25), OAK)
	for i in 6:
		var foot := p + X*(i*1.86-4.65)+Y*1.14+Z*3.6
		box(foot, Vector3(0.93,0.24,0.93), STONE)
		cylinder(foot+Y*0.24,0.42,0.35,0.28, CREAM)
		cylinder(foot+Y*0.52,0.34,0.27,3.48, RED,16)
		cylinder(foot+Y*4,0.34,0.45,0.25, CREAM)
		box(foot+Y*4.25, Vector3(0.92,0.23,0.92), STONE)
	box(p+Y*5.6, Vector3(11.2,0.59,8.8), OAK)
	box(p+Y*5.92, Vector3(11.3,0.13,8.94), SOLID, LINEN)
	for i in 19:
		var ornament := p+X*(i*0.59-5.31)+Y*5.68+Z*4.43
		box(ornament,Vector3(0.19,0.4,0.18),OAK,RED)
		box(ornament+Y*0.34,Vector3(0.28,0.13,0.27),OAK)
	box(p+Y*6.12,Vector3(11.8,0.13,9.42),OAK)
	box(p+Y*6.25,Vector3(11.49,0.06,9.35),SOLID,RED)
	var peak := p+Y*8.38
	for s: int in [-1,1]:
		var side := p+Y*6.2+Z*4.6*s
		quad(side-X*5.7, side+X*5.7, peak+Z*4.6*s, peak+Z*4.6*s, PLASTER)
		for t: int in [-1,1]:
			beam(side+X*5.8*t,peak+Z*4.6*s,0.22,WOOD)
		var eave := p + X*5.8*s + Y*6.2
		quad(eave-Z*4.6, eave+Z*4.6, peak+Z*4.6, peak-Z*4.6, TILE)
		for i in 23:
			box(eave+Z*(i*0.4-4.4),Vector3(0.21,0.14,0.31),TILE)
		beam(peak+Z*4.7*s, peak+Z*4.9*s+Y*0.52,0.21,RED)
		for i in 5:
			box(p+Z*s*4.63+Y*6.42+X*(i*0.46-0.92),Vector3(0.31,0.22,0.06),OAK)
	box(peak,Vector3(0.26,0.16,9.46),TILE)
	for i in 3:
		stall(Vector3(i*5.2-6.9,0.06,6.35), [CREAM,Color("b97046"),CREAM][i])
	cistern(Vector3(7.1,0.06,2.8))
	for i in 4:
		vessel(Vector3(5.1+i*0.69,0.06,6.6))


func gate() -> void:
	for s: int in [-1,1]:
		var tower := X * s * 5.25
		box(tower-Y*0.22,Vector3(4.8,6.8,4.6),STONE,CREAM,4)
		box(tower+Y*6.58, Vector3(5,0.4,4.8),STONE)
		roof(tower+Y*7,4.9,4.7,1.18,Color("ddd0be"))
		for slot in [-0.62,0.62]:
			box(tower+X*slot+Z*2.32+Y*4.83,Vector3(0.24,0.95,0.05),SOLID,DARK)
		box(X*s*29-Y*0.22,Vector3(43,4.2,1.55),STONE,CREAM,4.8)
		for i in 26:
			box(X*s*(8.4+i*1.65)+Y*3.95,Vector3(1,0.58,1.54),STONE)
		box(X*2.83*s+Z*1.6,Vector3(0.26,4.6,2.75),OAK)
	box(Y*4.55,Vector3(6.1,0.7,1.8),OAK)
	box(Y*5.25,Vector3(6.1,0.65,1.55),STONE)


func home(tint: Color, variant := 0) -> void:
	plane(Y*0.035,9.3,9.3,PAVING,Color("e6cfa7"))
	room(Vector3(0,0,-2.9),8.9,3.35,2.95+variant*0.11,tint)
	if variant==1:
		for j in 4:
			var x := -1.65+j*1.28
			cylinder(Vector3(x,0.06,0.13),0.12,0.09,2.35,CREAM,8,STONE)
		roof(Vector3(0.26,2.41,-0.5),4.55,1.55,0.41,Color("efdabb"))
	elif variant==2:
		for side in [-1,1]:
			box(Vector3(side*1.15,0,4.33),Vector3(0.34,2.38,0.4),STONE)
		roof(Vector3(0,2.38,4.32),2.95,0.89,0.53)
		vessel(Vector3(-1.7,0.05,3.64),1.24)
	elif variant==3:
		room(Vector3(3.22,0,1.57),2.64,4.77,2.36,Color("eab989"),false)
	room(Vector3(-3.25,0,1.34),2.6,4.66,2.5,CREAM,false)
	box(Vector3(4.35,0,1.66),Vector3(0.36,1.6,5.8),PLASTER)
	for sign_x: int in [-1,1]:
		box(Vector3(2.78*sign_x,0,4.4),Vector3(3.4,1.35,0.42),STONE)
		box(Vector3(2.78*sign_x,1.35,4.4),Vector3(3.52,0.12,0.54),TILE)
	cistern(Vector3(0.36,0.05,1.6))
	if variant==3:
		return
	for i in 3:
		vessel(Vector3(3.6,0.05,i*0.75),0.84)
	for z in [0,3]:
		box(Vector3(2.41,0,z),Vector3(0.1,2.46,0.1),OAK)
	for i in 9:
		box(Vector3(3.32,2.41,i*0.39),Vector3(2.1,0.11,0.14),OAK)


func sacks(p: Vector3, count: int) -> void:
	for i in count:
		var place := p + X*(i%4)*0.63 - Z*floorf(i/4.0)*0.55
		cylinder(place,0.25,0.32,0.55,LINEN,8)
		cylinder(place+Y*0.55,0.32,0.092,0.27,LINEN,8)
		cylinder(place+Y*0.82,0.062,0.13,0.1,WOOD,7)


func building(site: Dictionary, radius: float, tint: Color) -> void:
	if not site.built:
		plane(Y*0.03, radius*1.5, radius*1.5, DIRT)
		for s: int in [-1,1]:
			for t: int in [-1,1]:
				box(Vector3(s*radius*0.65,0,t*radius*0.65),Vector3(0.15,2.32,0.15),OAK)
			box(Vector3(s*radius*0.65,2,0),Vector3(0.15,0.18,radius*1.4),OAK)
			box(Vector3(0,0,s*radius*0.65),Vector3(radius*1.4,0.55,0.46),STONE)
		return
	match site.kind:
		"forum","capitol": forum()
		"fishery","port":
			var port: bool = site.kind == "port"
			var w := 5.6 if port else 2.6
			var length := int(68+site.pos[1])
			for i in length:
				box(Vector3(0,0.06,-i),Vector3(w,0.21,0.98),OAK)
				if i%4 == 0:
					for side: int in [-1,1]:
						cylinder(Vector3(side*w*0.46,-3,-i),0.15,0.15,3.88,WOOD,8,OAK)
			room(Vector3(-1.35,0,1.1),5.2,3.8,2.7,tint)
			for i in 5:
				vessel(Vector3(2+i*0.32,0.1,3.1-i%2),0.82)
			if port:
				stall(Vector3(4.1,0,0.1),LINEN)
				ship_at(Vector3(5,-1,-length+5))
		"smith","guild":
			room(-Z*1.66,8,4.4,3.17,tint)
			cylinder(Vector3(2,0,1.6),1.33,0.78,2.81,RED,14,STONE)
			cylinder(Vector3(2,2.81,1.6),0.76,0.43,2.6,Color("8e715c"),10,STONE)
			box(Vector3(2,0.47,2.61),Vector3(1.14,1.3,0.25),SOLID,DARK)
			box(Vector3(2,0.48,2.76),Vector3(0.76,0.51,0.19),SOLID,Color("ff7d24"))
			for i in 4:
				box(Vector3(-2.6,0.22*i,2),Vector3(1.65,0.2,1.22),OAK)
			box(Vector3(-2.6,0.9,2),Vector3(1.21,0.24,0.46),SOLID,DARK)
			if site.kind == "guild":
				stall(Vector3(-2,0,4.3),RED)
		"quarry","mine":
			plane(Y*0.06,8.7,8.4,DIRT)
			for i in 12:
				box(Vector3((i%4)*1.8-2.7,0,-3+floori(i/4.0)),Vector3(1.78,3.6-floori(i/4.0),1.21),STONE,Color("ad9680"))
			for i in 4:
				box(Vector3(-3+i*0.87,0,2.3),Vector3(0.78,0.65,1.3),STONE)
			for side: int in [-1,1]:
				box(Vector3(side*1.33,0,0.32),Vector3(0.27,3.26,0.27),OAK)
			box(Vector3(0,3.16,0.32),Vector3(3.5,0.22,0.34),OAK)
			if site.kind == "mine":
				box(Vector3(0,0,-0.36),Vector3(2.3,2.62,0.3),SOLID,DARK)
				roof(Vector3(0,3.4,0),3.6,2,0.62)
			beam(Vector3(2,0,2),Vector3(2,5,2),0.29,WOOD)
			beam(Vector3(2,4.2,2),Vector3(-1,5,2),0.19,WOOD)
			beam(Vector3(-1,5,2),Vector3(-1,1.1,2),0.04,WOOD)
		"forester":
			room(Vector3(0,0,-2),5.6,3.3,2.6,CREAM)
			for j in 4:
				for i in 5-j:
					box(Vector3(0,0.32*j,0.68+0.35*i+0.16*j),Vector3(6,0.31,0.33),OAK)
		"house":
			home(tint,absi(hash(site.pos))%4)
			if site.tier>1 or site.extra:
				room(Vector3(0,3.35,-2.88),7.4,3,2.6,CREAM if site.tier<4 else Color("eddaa9"))
			if site.specialty:
				stall(Vector3(0,0,3.9),RED)
		"gate": gate()
		"exit":
			cylinder(Vector3.ZERO,0.55,0.47,2.6,CREAM,12,STONE)
			box(Y*2.6,Vector3(1.23,0.2,1.23),STONE)
		"farm":
			plane(Y*0.03,19,19,DIRT,Color("b89b73"))
			for i in 26:
				box(Vector3(i*0.7-8.75,0,0),Vector3(0.45,0.13,18.7),STRAW)
			for s: int in [-1,1]:
				for i in 10:
					box(Vector3(i*2-9,0,s*9.4),Vector3(0.13,1.0,0.13),OAK)
				box(Z*s*9.4+Y*0.65,Vector3(18,0.12,0.09),OAK)
		"yard", "granary":
			plane(Y*0.04,radius*1.73,radius*1.56,DIRT)
			room(-Z*1.82,9,5.2,3.54,tint)
			stall(Vector3(-2,0,2.2),CREAM)
			sacks(Vector3(1.25,0,3),12)
			if site.kind == "yard":
				for i in 7:
					box(Vector3(-5.84,0.32*i,-0.6),Vector3(1.1,0.28,6.4),OAK)
				for i in 4:
					vessel(Vector3(i*0.84,0,5))
		"mill", "oven":
			room(-Z*1.1,7.1,4.8,3.1,tint)
			if site.kind == "oven":
				cylinder(Vector3(2.2,0,2.05),1.26,1.18,1.3,CREAM,14,STONE)
				cylinder(Vector3(2.2,1.3,2.05),1.18,0.35,1.22,CLAY)
				box(Vector3(2.2,0.61,3.2),Vector3(0.95,0.63,0.2),SOLID,DARK)
				box(Vector3(2.2,2.35,2.05),Vector3(0.67,2,0.68),STONE)
			else:
				cylinder(Vector3(2,0,2.8),1.1,0.86,1.25,CREAM,12,STONE)
				cylinder(Vector3(2,1.25,2.8),0.85,0.45,0.68,WOOD)
				box(Vector3(2,1.9,2.8),Vector3(3.6,0.15,0.15),OAK)
			sacks(Vector3(-3,0,2.6),6)


		_: civil(site,radius,tint)


func colonnade(tint: Color, sacred: bool) -> void:
	for i in 4:
		box(Y*0.22*i,Vector3(11.2-i*0.45,0.23,10.4-i*0.44),STONE,CREAM)
	room(Y*0.88-Z*1.23,8.8,6.1,4.9,tint)
	for i in 6:
		var p := X*(i*1.6-4)+Z*3.64+Y*0.88
		cylinder(p,0.43,0.39,0.29,CREAM,12,STONE)
		cylinder(p+Y*0.29,0.32,0.26,3.78,CREAM,16,PLASTER)
		cylinder(p+Y*4.07,0.28,0.46,0.34,CREAM,12,STONE)
	box(Y*5.25+Z*3.28,Vector3(9.55,0.42,1.73),SOLID,RED if sacred else WOOD)
	roof(Y*5.65+Z*2.96,9.2,2.4,0.68,tint)
	if sacred:
		cylinder(Y*0.94+Z*2.2,0.52,0.32,1.5,CREAM,12,STONE)


func civil(site: Dictionary, r: float, tint: Color) -> void:
	var kind: String = site.kind
	if kind=="ruin":
		plane(Y*0.035,1,1,DIRT)
		return
	plane(Y*0.04,r*1.65,r*1.65,PAVING if kind in ["market","temple","baths","theatre","curia"] else DIRT)
	match kind:
		"market":
			for s: int in [-1,1]:
				stall(X*2.4*s-Z*2.35,RED if s>0 else Color("537b74"))
				stall(X*2.4*s+Z*2.12,Color("dba854") if s>0 else RED)
			sacks(-X*1.1,4)
		"well","fountain","garden":
			cistern(Vector3.ZERO)
			if kind=="well":
				for s: int in [-1,1]:
					box(X*1.12*s,Vector3(0.13,2.8,0.14),OAK)
				roof(Y*2.8,2.7,2.1,0.65)
			else:
				cylinder(Y*1.04,0.2,0.16,1.38,CREAM,12,STONE)
				cylinder(Y*2.35,0.55,0.71,0.27,CREAM,16,STONE)
				for s: int in [-1,1]:
					box(Z*1.8*s,Vector3(2.72,0.4,0.45),STONE)
		"curia","temple": colonnade(tint,kind=="temple")
		"theatre":
			for band in 7:
				var radius := 3.2+band*0.47
				for j in 16:
					var p := -Z.rotated(Y,(j-8)*PI/16)*radius+Y*(0.04+0.36*band)
					var q := -Z.rotated(Y,(j-7)*PI/16)*radius+Y*(0.04+0.36*band)
					beam(p,q,0.55,CREAM)
			box(Z*2.4,Vector3(10,0.75,2.2),OAK)
		"monument","aqueduct","arch":
			var h := r*1.3
			for s: int in [-1,1]:
				var p := X*s*r*0.57
				box(p,Vector3(r*0.4,h,r*0.58),STONE,tint)
				for j in 3:
					box(p+Y*(h-0.93+j*0.31),Vector3(r*(0.5+j*0.15),0.32,r*0.6),STONE,CREAM)
			box(Y*h,Vector3(r*1.93,r*0.28,r*0.66),STONE,tint)
			if kind=="monument":
				box(Y*(h+1.6),Vector3(10.6,0.65,5.76),STONE,CREAM)
				box(Y*(h+0.76)+Z*2.68,Vector3(6.2,1.15,0.09),SOLID,Color("a68546"))
			if site.closed:
				box(Vector3.ZERO,Vector3(4,h-0.6,0.25),OAK)
		"wall","tower","watch":
			var h := 3.1+float(site.tier) if kind=="wall" else 6.8
			var w := 7.7 if kind=="wall" else 4.3
			box(Vector3.ZERO,Vector3(w,h,2 if kind=="wall" else 4.3),STONE,tint)
			if kind=="wall":
				for j in 5:
					box(Y*h+X*(j-2)*1.58,Vector3(0.92,0.78,2),STONE)
			else:
				roof(Y*h,4.5,4.5,1.3)
				for s: int in [-1,1]:
					box(Y*(h-1.88)+X*s*0.89+Z*2.17,Vector3(0.28,0.86,0.07),SOLID,DARK)
				box(Y*4+Z*2.21,Vector3(1,2.6,0.1),SOLID,RED)
		"millrace":
			room(-X*1.65,4.2,5.2,3.6,tint)
			var axle := Vector3(2,2.36,0)
			for j in 18:
				var p := axle+Z.rotated(X,j*TAU/18)*2.25
				box(p,Vector3(1.8,0.26,0.3),OAK)
				beam(axle,p,0.14,WOOD)
				beam(p,axle+Z.rotated(X,(j+1)*TAU/18)*2.25,0.19,WOOD)
		"reservoir","salina":
			for j in 3:
				box(Z*(j-1)*r*0.75,Vector3(r*1.6,0.58,0.29),STONE)
			for s: int in [-1,1]:
				box(X*s*r*0.8,Vector3(0.29,0.58,r*1.56),STONE)
			plane(Y*0.41,r*1.6,r*1.46,SOLID,Color("64948a") if kind=="reservoir" else Color("becfc1"))
		"pasture","stable":
			plane(Y*0.055,r*1.58,r*1.56,GRASS)
			for s: int in [-1,1]:
				for j in 9:
					box(X*(j-4)*r*0.2+Z*s*r*0.8,Vector3(0.14,1.22,0.14),OAK)
				for h in [0.4,0.9]:
					box(Y*h+Z*s*r*0.8,Vector3(r*1.65,0.13,0.12),OAK)
					box(Y*h+X*s*r*0.8,Vector3(0.12,0.13,r*1.65),OAK)
			room(-Z*r*0.47,7.2,3.8,2.45,tint)
			for j in mini(12,int(site.herd+site.young)):
				var p := Vector3((j%4)*2.85-4.25,0.6,1.8*floorf(j/4.0))
				var coat := CREAM if site.mode else Color("926349")
				box(p,Vector3(1.35,0.62,0.56),SOLID,coat)
				box(p+X*0.75+Y*0.27,Vector3(0.51,0.49,0.45),SOLID,coat)
				for a: int in [-1,1]:
					for b: int in [-1,1]:
						box(p-Y*0.6+X*a*0.48+Z*b*0.19,Vector3(0.1,0.65,0.09),SOLID,DARK)
		_:
			room(-Z*r*0.3,1.38*r,0.94*r,2.88+0.31*site.tier,tint)
			if kind in ["forge","kiln","baths","brewer"]:
				cylinder(X*2.44+Z*2.64,1.28,0.96,1.6,CREAM,12,STONE)
				cylinder(X*2.44+Z*2.64+Y*1.6,0.96,0.48,2.86,CLAY)
				box(X*2.44+Z*3.72+Y*0.26,Vector3(1.1,0.87,0.15),SOLID,DARK)
			elif kind in ["saw","joiner","station","grove"]:
				for j in 4:
					box(Vector3(0,0.32*j,2.92),Vector3(6,0.31,1.03),OAK)
			else:
				stall(X*1.45+Z*2.45,RED if kind in ["legion","exchange"] else Color("61898d"))
			for j in 3:
				vessel(Vector3(-2.9,0.05,1.74+j*0.76),0.84)


func skiff() -> void:
	var floor_pos := Y*0.08
	box(floor_pos,Vector3(1.18,0.15,3.7),OAK)
	for side: int in [-1,1]:
		var start := X*side*0.8+Y*0.52
		var lower := X*side*0.56-Y*0.18
		quad(lower-Z*1.8,lower+Z*1.8,start+Z*1.86,start-Z*1.86,OAK)
		for end: int in [-1,1]:
			var tip := Z*end*2.84
			quad(lower+Z*end*1.8,tip-Y*0.18,tip+Y*0.73,start+Z*end*1.86,OAK)
			beam(start+Z*end*1.86,tip+Y*0.73,0.074,WOOD)
		beam(start-Z*1.86,start+Z*1.86,0.084,WOOD)
		beam(Y*0.73,Z*0.94+X*side*2.0,0.065,WOOD)
		box(Z*side+Y*0.38,Vector3(1.43,0.09,0.44),OAK)
	cylinder(Y*0.42,0.26,0.2,0.57,LINEN,9)
	cylinder(Y*0.99,0.16,0.14,0.29,Color("b77f57"),9)
	cylinder(Y*1.27,0.34,0.13,0.14,LINEN,10)
	vessel(-Z*1.54+Y*0.2,0.7)


func ship_at(p: Vector3) -> void:
	var start := vertices.size()
	ship()
	for i in range(start,vertices.size()):
		vertices[i] += p


func ship() -> void:
	for s: int in [-1,1]:
		beam(Y*0.58+Z*s*5.2,Y*2.6+Z*s*6.6,0.35,WOOD)
		for t: int in [-1,1]:
			var mid := X*t*1.85+Y*1.32
			var end := Z*s*4.1+X*t*1.48+Y*1.52
			var tip := Z*s*6.26+Y*2.21
			quad(X*t*1.14-Y*0.3,X*t*0.98+Z*s*3.65-Y*0.35,end,mid,OAK)
			quad(X*t*0.98+Z*s*3.65-Y*0.35,Z*s*5.18-Y*0.38,tip,end,OAK)
			quad(mid,end, Z*s*4.1+Y*1.52,Y*1.32,OAK)
			quad(end,tip,Z*s*4.1+Y*1.52,Z*s*4.1+Y*1.52,OAK)
			beam(mid,end,0.18,WOOD)
			beam(end,tip,0.18,WOOD)
	box(Y*0.2,Vector3(0.18,9.6,0.18),OAK)
	var spar := Vector3(0.58,0,-0.815)
	beam(Y*8.95-spar*4.42,Y*8.95+spar*4.42,0.15,WOOD)
	for i in 12:
		var x := -4.1+i*0.68
		var a := spar*x+Y*3.8+Z*(0.87-0.048*x*x)
		var b := spar*(x+0.68)+Y*3.8+Z*(0.87-0.048*(x+0.68)*(x+0.68))
		quad(a,b,spar*(x+0.68)+Y*8.9,spar*x+Y*8.9,SOLID,LINEN if i%2 else CREAM)
		beam(a,b,0.07,WOOD)
		if i % 4 == 0:
			beam(a,Y*8.9+spar*x,0.055,WOOD)
	beam(Y*9,Z*5.8+Y*1.7,0.052,WOOD)
	beam(Y*9,-Z*5.8+Y*1.7,0.052,WOOD)


func citizen(tunic: Color) -> void:
	var skin := Color("bd865c")
	cylinder(Y*0.56,0.31,0.2,0.48,tunic,8)
	cylinder(Y*1.04,0.22,0.26,0.38,tunic,8)
	cylinder(Y,0.23,0.22,0.076,DARK,9)
	cylinder(Y*1.4,0.105,0.115,0.11,skin,8)
	cylinder(Y*1.48,0.119,0.16,0.24,skin,9)
	cylinder(Y*1.67,0.162,0.115,0.112,DARK,9)
	box(Y*1.56+Z*0.151,Vector3(0.047,0.072,0.048),SOLID,skin)
	beam(Y*1.03-X*0.19+Z*0.13,Y*1.42+X*0.15+Z*0.18,0.056,WOOD)
	for s: int in [-1,1]:
		beam(Vector3(s*0.22,1.34,0), Vector3(s*0.32,1.11,0),0.15,tunic)
		beam(Vector3(s*0.32,1.12,0), Vector3(s*0.32,0.86,0.085),0.105,skin)


func legionary(shade: Color) -> void:
	citizen(shade)
	cylinder(Y*1.67,0.19,0.115,0.17,Color("d2b575"),12)
	cylinder(Y*1.66,0.21,0.21,0.036,Color("d6bc83"),12)
	box(Y*1.8,Vector3(0.075,0.14,0.27),SOLID,shade)
	for s: int in [-1,1]:
		box(X*s*0.114+Y*0.06,Vector3(0.13,0.66,0.14),SOLID,Color("986449"))
		box(X*s*0.114+Z*0.04,Vector3(0.17,0.12,0.29),OAK)
	box(X*0.21+Y*0.54+Z*0.34,Vector3(0.6,0.94,0.12),SOLID,shade)
	box(X*0.21+Y*0.56+Z*0.41,Vector3(0.07,0.9,0.03),SOLID,LINEN)
	box(X*0.21+Y*0.94+Z*0.43,Vector3(0.27,0.2,0.06),SOLID,WOOD)
	box(-X*0.4+Z*0.12,Vector3(0.048,2.44,0.048),OAK)
	cylinder(-X*0.4+Z*0.12+Y*2.44,0.092,0.01,0.35,CREAM,6)


func wagon() -> void:
	box(Vector3(0,0.62,-1),Vector3(1.42,0.19,2.04),OAK)
	for s: int in [-1,1]:
		box(Vector3(s*0.7,0.78,-1),Vector3(0.084,0.55,2.1),OAK)
		box(Vector3(s*0.63,0.91,0.88),Vector3(0.1,0.12,2.6),OAK)
		for j in 16:
			var center := Vector3(s*0.86,0.65,-1.05)
			var a := Y.rotated(X,j*TAU/16)
			var b := Y.rotated(X,(j+1)*TAU/16)
			beam(center+a*0.64,center+b*0.64,0.106,WOOD)
			if j%2 == 0:
				beam(center,center+a*0.62,0.06,WOOD)
	# Draft animal, yoke and horns
	var hide := Color("c4a57f")
	for z in [1.12,1.5,1.9,2.14]:
		var p := Vector3(0,0.59,z)
		cylinder(p,0.19,0.45,0.37,hide,10)
		cylinder(p+Y*0.37,0.45,0.4,0.39,hide,10)
		cylinder(p+Y*0.76,0.4,0.22,0.2,hide,10)
	cylinder(Vector3(0,0.86,2.45),0.26,0.35,0.67,hide,10)
	cylinder(Vector3(0,0.8,2.93),0.13,0.26,0.61,hide,10)
	cylinder(Vector3(0,0.82,3),0.14,0.17,0.16,DARK,10)
	cylinder(Vector3(0,1.41,2.87),0.26,0.155,0.19,hide,10)
	beam(Vector3(0,1.28,0.8),Vector3(0,0.48,0.56),0.07,WOOD)
	box(Vector3(0,1.52,2.1),Vector3(1.6,0.15,0.15),OAK)
	for s: int in [-1,1]:
		beam(Vector3(0,1.47,2.74),Vector3(0.45*s,1.55,2.9),0.09,LINEN)
		beam(Vector3(0.45*s,1.55,2.9),Vector3(0.57*s,1.84,3.02),0.068,LINEN)
		cylinder(Vector3(0.19*s,1.29,3.06),0.043,0.043,0.062,DARK,8)
		for z in [1,2.14]:
			beam(Vector3(0.32*s,0.04,z),Vector3(0.32*s,0.95,z),0.18,hide)
