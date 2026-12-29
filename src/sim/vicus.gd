extends RefCounted
## A quadratic survey with a row of adjoining courtyard parcels on its outer
## bank. Bake the curve once into the same segments used for pathfinding.
const Roads := preload("res://src/sim/roads.gd")


static func polygon(raw: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for pair in raw:
		result.append(Roads.point(pair))
	return result


static func touches(raw: Array, center: Vector2, radius: float) -> bool:
	var poly := polygon(raw)
	if Geometry2D.is_point_in_polygon(center,poly):
		return true
	for i in poly.size():
		if Geometry2D.get_closest_point_to_segment(center,poly[i-1],poly[i]).distance_to(center)<radius:
			return true
	return false


static func crosses(raw: Array, a: Vector2, b: Vector2) -> bool:
	var poly := polygon(raw)
	if Geometry2D.is_point_in_polygon(a,poly) or Geometry2D.is_point_in_polygon(b,poly):
		return true
	for i in poly.size():
		if Geometry2D.segment_intersects_segment(a,b,poly[i-1],poly[i])!=null:
			return true
	return false


static func valid(raw: Variant, center: Vector2, kind := "house") -> bool:
	if not raw is Array or raw.size()<3 or raw.size()>10 or kind not in ["farm","house"] or kind=="house" and raw.size()!=4:
		return false
	for pair in raw:
		if not pair is Array or pair.size()!=2:
			return false
		for v in pair:
			if typeof(v) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(v):
				return false
		if absf(pair[0])>300 or pair[1]<-40 or pair[1]>300:
			return false
	var poly := polygon(raw)
	if not Geometry2D.is_point_in_polygon(center,poly) or Geometry2D.convex_hull(poly).size()!=poly.size()+1:
		return false
	for a in poly.size():
		for b in range(a+2,poly.size()):
			if a==0 and b==poly.size()-1:
				continue
			if Geometry2D.segment_intersects_segment(poly[a-1],poly[a],poly[b-1],poly[b])!=null:
				return false
	if kind=="farm" and (area(raw)<180 or area(raw)>1100):
		return false
	for i in poly.size():
		if Geometry2D.get_closest_point_to_segment(center,poly[i-1],poly[i]).distance_to(center)<5.95:
			return false
	return Geometry2D.triangulate_polygon(poly).size()==3*(poly.size()-2)


static func area(raw: Array) -> float:
	var total := 0.0
	for i in raw.size():
		total += Roads.point(raw[i-1]).cross(Roads.point(raw[i]))
	return absf(total)*0.5


static func field(t, corners: Array, commit := false) -> String:
	if corners.size()<3 or corners.size()>10:
		return "Mark 3–10 corners, then click the first to close."
	var center := Vector2.ZERO
	var door := Vector2.INF
	for p in corners:
		if not t._valid_point(p):
			return "Mark each corner on land."
		center += Roads.point(p)
		var near := Roads.nearest(Roads.point(p),t.roads,10.0)
		if near.is_finite():
			if near.distance_to(Roads.point(p))<2.3:
				return "Leave room for the road shoulder."
			door = near
	if not door.is_finite():
		return "Place one corner 3–10 m from a road."
	center /= corners.size()
	if not valid(corners,center,"farm"):
		return "Draw a convex field of 180–1100 m² with room for a 12 m center."
	var issue := conflict(t,corners,center,"farm")
	if issue:
		return issue
	if t.timber_left()<t.definitions.farm.wood:
		return "Insufficient timber for a field."
	if commit:
		var lot: Dictionary = t._site("farm",center)
		lot.door = Roads.pair(door)
		lot.parcel = corners.duplicate(true)
		t.sites.append(lot)
		t._rebuild()
		t._reroute()
	return ""


static func conflict(t, parcel: Array, center: Vector2, kind := "house") -> String:
	if not valid(parcel,center,kind):
		return "Keep every plot on land and ease the bend."
	for site in t.sites:
		if site.kind=="ruin":
			continue
		if not site.has("parcel") and touches(parcel,Roads.point(site.pos),t.definitions[site.kind].radius):
			return "An existing building needs this land."
		if site.has("parcel") and Geometry2D.intersect_polygons(polygon(parcel),polygon(site.parcel)):
			return "An existing courtyard needs this land."
	for edge in t.roads+t.civic.d.channels:
		if crosses(parcel,Roads.point(edge[0]),Roads.point(edge[1])):
			return "The plots cross a road or canal. Try the other side."
	return ""


static func survey(t, start: Vector2, end: Vector2, handle: Vector2, commit := false, depth := 16.5) -> Dictionary:
	if depth<15 or depth>27:
		return {"error":"Choose a plot depth of 15–27 m."}
	var a := Roads.nearest(start,t.roads,4.0)
	if not a.is_finite():
		return {"error":"Start on an existing street."}
	if not end.is_finite() or not handle.is_finite():
		return {"error":"Pick the street end, then the side for homes."}
	var span := a.distance_to(end)
	if span<34 or span>136:
		return {"error":"Draw a 34–136 m street."}
	var count := floori(span/17.0)
	var cost := count*int(t.definitions.house.wood)
	if t.timber_left()<cost:
		return {"error":"Reserve %d timber for this street." % cost}
	var axis := a.direction_to(end)
	var normal := Vector2(-axis.y,axis.x)
	var offset := clampf((handle-a).dot(normal),-span*0.35,span*0.35)
	if offset<0:
		normal = -normal
	var control := a.lerp(end,0.5)+normal*absf(offset)
	var lines := []
	var homes := []
	var last := a
	var front := Vector2.ZERO
	var back := Vector2.ZERO
	var center := Vector2.ZERO
	for k in 2*count+1:
		var u := float(k)/(2*count)
		var point := a.bezier_interpolate(a.lerp(control,2.0/3.0),end.lerp(control,2.0/3.0),end,u)
		if k>0:
			var issue: String = t.road_error(last,point)
			if issue:
				return {"error":issue}
			lines.append([Roads.pair(last),Roads.pair(point)])
		last = point
		var tangent := (control-a).lerp(end-control,u).normalized()
		var side := Vector2(-tangent.y,tangent.x)*signf(axis.cross(normal))
		if k%2:
			center = point+side*9.4
			continue
		var near := point+side*2.5
		var far := point+side*(depth+2.5)
		if k>0:
			var parcel := [Roads.pair(front),Roads.pair(near),Roads.pair(far),Roads.pair(back)]
			var issue := conflict(t,parcel,center)
			if issue:
				return {"error":issue}
			for edge in lines:
				if crosses(parcel,Roads.point(edge[0]),Roads.point(edge[1])):
					return {"error":"Ease the bend at the street edge."}
			var lot: Dictionary = t._site("house",center)
			lot.parcel = parcel
			lot.depth = depth
			lot.curve = [Roads.pair(a),Roads.pair(control),Roads.pair(end)]
			lot.door = lines[-1][0].duplicate()
			lot.survey = [t.sites.size(),t.roads.size(),count]
			lot.survey_lines = lines.duplicate(true) if k==2*count else []
			homes.append(lot)
		front = near
		back = far
	if commit:
		t.roads.append_array(lines)
		t.sites.append_array(homes)
		t._rebuild()
		t._reroute()
	return {"error":"","lines":lines,"homes":homes,"cost":cost}
