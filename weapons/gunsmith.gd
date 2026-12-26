class_name Gunsmith
extends Object
## Every weapon and every part there is, and what comes out when they're put together.

const WEAPONS: Dictionary[StringName, WeaponData] = {
	&"rifle": preload("res://weapons/rifle.tres"),
	&"smg": preload("res://weapons/smg.tres"),
	&"shotgun": preload("res://weapons/shotgun.tres"),
	&"marksman": preload("res://weapons/marksman.tres"),
	&"sniper": preload("res://weapons/sniper.tres"),
	&"heavy": preload("res://weapons/heavy.tres"),
	&"carbine": preload("res://weapons/carbine.tres"),
	&"cannon": preload("res://weapons/cannon.tres"),
	&"pistol": preload("res://weapons/pistol.tres"),
}
const PARTS: Dictionary[StringName, WeaponPart] = {
	&"barrel_short": preload("res://weapons/parts/barrel_short.tres"),
	&"barrel_long": preload("res://weapons/parts/barrel_long.tres"),
	&"suppressor": preload("res://weapons/parts/suppressor.tres"),
	&"compensator": preload("res://weapons/parts/compensator.tres"),
	&"red_dot": preload("res://weapons/parts/red_dot.tres"),
	&"scope": preload("res://weapons/parts/scope.tres"),
	&"scope_4x": preload("res://weapons/parts/scope_4x.tres"),
	&"scope_6x": preload("res://weapons/parts/scope_6x.tres"),
	&"smart_scope": preload("res://weapons/parts/smart_scope.tres"),
	&"thermal": preload("res://weapons/parts/thermal.tres"),
	&"stock_none": preload("res://weapons/parts/stock_none.tres"),
	&"stock_padded": preload("res://weapons/parts/stock_padded.tres"),
	&"grip": preload("res://weapons/parts/grip.tres"),
	&"bipod": preload("res://weapons/parts/bipod.tres"),
	&"launcher": preload("res://weapons/parts/launcher.tres"),
	&"laser": preload("res://weapons/parts/laser.tres"),
	&"magazine_long": preload("res://weapons/parts/magazine_long.tres"),
	&"rounds_subsonic": preload("res://weapons/parts/rounds_subsonic.tres"),
	&"rounds_ap": preload("res://weapons/parts/rounds_ap.tres"),
}
## The marker on a weapon's model where parts of each kind go.
const MOUNTS: Dictionary[WeaponPart.Slot, NodePath] = {
	WeaponPart.Slot.MUZZLE: ^"Muzzle", WeaponPart.Slot.OPTIC: ^"Rail", WeaponPart.Slot.STOCK: ^"Butt", WeaponPart.Slot.UNDER: ^"Under",
	WeaponPart.Slot.SIDE: ^"Side"}
## Where the sights of something with slow rounds are set to.
const SLOW_ZERO_M: float = 100.0


static func parts_for(weapon: StringName) -> Array[StringName]:
	return PARTS.keys().filter(func(part: StringName) -> bool: return weapon in PARTS[part].fits)


## A weapon of its own with these parts on it. Whatever doesn't fit stays off, and so does a second part of a kind.
static func build(weapon: StringName, parts: Array[StringName]) -> WeaponData:
	var data: WeaponData = WEAPONS[weapon].duplicate()
	var on: Array[WeaponPart] = []
	for id: StringName in parts_for(weapon):
		if id in parts and not on.any(func(other: WeaponPart) -> bool: return other.slot == PARTS[id].slot):
			on.append(PARTS[id])
	on.sort_custom(func(a: WeaponPart, b: WeaponPart) -> bool: return a.slot < b.slot)
	data.parts = on
	for part: WeaponPart in on:
		data.weight_kg += part.weight_kg
		data.muzzle_velocity *= part.velocity
		if part.fastest < data.muzzle_velocity:
			data.muzzle_velocity = part.fastest
			data.zero_m = minf(data.zero_m, SLOW_ZERO_M)
		data.damage *= part.damage
		data.penetration += part.pierces
		data.magazine_size = roundi(data.magazine_size * part.rounds)
		data.magazine_kg *= part.rounds
		data.reload_seconds *= part.reloading
		data.recoil *= part.recoil
		data.recoil_lying *= part.recoil_lying
		data.handling *= part.handling
		data.handling_in_the_dark *= part.handling_in_the_dark
		data.audible_radius *= part.carries
		data.grenades += part.grenades
		if part.slot == WeaponPart.Slot.OPTIC:
			data.magnification = part.magnifies
			data.zooms_out = part.zooms_out
			data.is_thermal = part.is_thermal
			data.measures = part.measures
		if part.suppresses:
			data.is_suppressed = true
			data.title += ", suppressed"
	return data


## Its model with everything on it. The markers end up where they belong with these parts.
static func assemble(data: WeaponData) -> Node3D:
	var weapon: Node3D = data.model.instantiate()
	for part: WeaponPart in data.parts:
		var replaced: Node3D = weapon.get_node_or_null("Model/" + part.hides) if part.hides else null
		if replaced:
			replaced.hide()
		if part.longer_m:
			_change_barrel(weapon, part.longer_m)
		if part.deeper_m:
			var magazine: MeshInstance3D = weapon.get_node("Model/Magazine")
			var half: float = magazine.get_aabb().get_center().y
			_move_corners(magazine, func(corner: Vector3) -> bool: return corner.y < half, Vector3.DOWN * part.deeper_m)
		if not part.model:
			continue
		var mount: Node3D = weapon.get_node(MOUNTS[part.slot])
		var piece: Node3D = part.model.instantiate()
		piece.position = mount.position
		weapon.add_child(piece)
		if part.slot == WeaponPart.Slot.OPTIC:
			piece.name = &"Optic"
			(weapon.get_node("Sight") as Node3D).position.y = mount.position.y + (piece.get_node("Sight") as Node3D).position.y
		elif part.slot == WeaponPart.Slot.MUZZLE:
			mount.position += (piece.get_node("End") as Node3D).position
	return weapon


## Moves everything in front of the marker Barrel, which stretches or shortens the tube behind it.
static func _change_barrel(weapon: Node3D, longer_m: float) -> void:
	var from: float = (weapon.get_node("Barrel") as Node3D).position.z
	(weapon.get_node("Muzzle") as Node3D).position.z -= longer_m
	for piece: MeshInstance3D in weapon.get_node("Model").find_children("*", "MeshInstance3D", true, false):
		if piece.get_aabb().position.z < from:
			_move_corners(piece, func(corner: Vector3) -> bool: return corner.z < from, Vector3.FORWARD * longer_m)


## Gives it a mesh of its own, with all of those corners somewhere else.
static func _move_corners(piece: MeshInstance3D, which: Callable, by: Vector3) -> void:
	var changed: ArrayMesh = ArrayMesh.new()
	for i: int in piece.mesh.get_surface_count():
		var surface: Array = piece.mesh.surface_get_arrays(i)
		var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
		for k: int in points.size():
			if which.call(points[k]):
				points[k] += by
		surface[Mesh.ARRAY_VERTEX] = points
		changed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
		changed.surface_set_material(i, piece.mesh.surface_get_material(i))
	piece.mesh = changed
