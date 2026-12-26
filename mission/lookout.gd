class_name Lookout
extends Node3D
## The squad on a broken gantry high above the level: what stands in front of the menus. They're copies that never move,
## so nobody down there can notice them.

## Where each of them stands on it, whether they crouch, how far they have their weapon up, and where they look compared
## with straight ahead.
const FIGURES: Array[Array] = [
	[Vector3(1.72, 0.0, 0.0), Operator.Stance.STAND, 0.0, Vector2(-0.25, -0.1)],
	[Vector3(2.62, 0.0, -0.3), Operator.Stance.CROUCH, 1.0, Vector2(-0.3, -0.26)],
	[Vector3(3.5, 0.0, 0.15), Operator.Stance.STAND, 1.0, Vector2(-0.12, -0.2)],
	[Vector3(4.42, 0.0, 0.1), Operator.Stance.STAND, 0.0, Vector2(0.45, 0.0)],
]
## The gantry, seen from the camera.
const AT: Vector3 = Vector3(0.0, -0.5, -6.6)
const STEEL: Color = Color(0.1, 0.105, 0.11, Solid.PLATE)
const REACH_M: float = 16.0


## Has the squad stand up there for a moment, unseen, and copies them.
func build(squad: Squad) -> void:
	_build_gantry()
	var before: Array[Vector3] = []
	var everyone: Array[Operator] = squad.everyone()
	for i: int in everyone.size():
		var figure: Array = FIGURES[i]
		var look: Vector2 = figure[3]
		before.append(everyone[i].position)
		var at: Vector3 = to_global(figure[0])
		everyone[i].settle(figure[1], at, at + global_basis * Vector3(sin(look.x), look.y, -cos(look.x)) * 60.0, figure[2])
	# Bones reach the graphics chip only with the next picture.
	await RenderingServer.frame_post_draw
	for i: int in everyone.size():
		var one: Operator = everyone[i]
		var statue: Node3D = one.body.statue()
		var weapon: Node3D = one.weapon.model.duplicate()
		var held_at: Transform3D = one.weapon.model.global_transform
		add_child(statue)
		statue.global_transform = statue.transform
		add_child(weapon)
		weapon.global_transform = held_at
		one.settle(Operator.Stance.STAND, squad.to_global(before[i]), squad.to_global(before[i] + Vector3.FORWARD * 100.0), 0.0)
	var drone: Node3D = Prop.create("drone")
	drone.position = Vector3(0.55, 2.0, -0.7)
	drone.rotation = Vector3(-0.12, 0.5, 0.06)
	add_child(drone)
	var glow: OmniLight3D = OmniLight3D.new()
	glow.position = Vector3(1.2, 2.6, -4.2)
	glow.light_color = Color(1.0, 0.62, 0.4)
	glow.light_energy = 1.9
	glow.omni_range = 9.0
	add_child(glow)


func _build_gantry() -> void:
	var deck: Solid = Solid.new()
	deck.box(Vector3(REACH_M, 0.16, 1.5), Vector3(0.95 + REACH_M / 2.0, -0.08, 0.0), Color(0.13, 0.13, 0.13, Solid.PLATE), Basis.IDENTITY, false)
	for side: float in [-0.75, 0.75] as Array[float]:
		deck.box(Vector3(REACH_M + 0.5, 0.42, 0.14), Vector3(0.6 + REACH_M / 2.0, -0.26, side), STEEL, Basis.IDENTITY, false)
	for i: int in 9:
		deck.box(Vector3(0.12, 0.3, 1.4), Vector3(1.4 + i * 1.7, -0.3, 0.0), STEEL, Basis.IDENTITY, false)
	# What's left of the railing, on the far side.
	for i: int in 6:
		var x: float = 3.3 + i * 1.6
		deck.box(Vector3(0.07, 1.05, 0.07), Vector3(x, 0.52, -0.72), STEEL, Basis(Vector3.BACK, 0.12 if i == 0 else 0.0), false)
	deck.box(Vector3(REACH_M - 4.0, 0.06, 0.06), Vector3(3.4 + (REACH_M - 4.0) / 2.0, 1.04, -0.72), STEEL, Basis.IDENTITY, false)
	deck.strip(Solid.Trim.HAZARD, Vector3(0.95, -0.24, 0.83), Vector3(2.6, -0.24, 0.83), 0.16, Vector3.BACK, STEEL)
	deck.strip(Solid.Trim.LIGHT, Vector3(3.0, -0.24, 0.83), Vector3(9.0, -0.24, 0.83), 0.045, Vector3.BACK, Color(1.0, 0.2, 0.08))
	add_child(deck)
