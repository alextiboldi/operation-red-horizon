extends TestCase
## Story 2.4: leaning out of cover shows the head and the weapon, and nothing else.

const ENEMY_M: float = 30.0
## How far the edge of the cover is from the middle of the body.
const EDGE_M: float = 0.32
const GRID_M: float = 0.015


func test_leaning_shows_only_the_head() -> void:
	add_floor()
	var x: float = -22.0
	for weapon: int in 2:
		for stance: Operator.Stance in [Operator.Stance.STAND, Operator.Stance.CROUCH] as Array[Operator.Stance]:
			for side: float in [-1.0, 1.0] as Array[float]:
				for gap: float in [0.31, 0.7] as Array[float]:
					x += 2.6
					_peek(x, weapon, stance, side, gap)
	await wait(2.5)


func test_a_wall_stops_the_lean() -> void:
	add_floor()
	add_box(Vector3(0.2, 3.0, 4.0), Vector3(0.42, 1.5, 0.0))
	var operator: Operator = add_operator()
	operator.lean = 1.0
	await wait(0.6)
	var eye: Vector3 = to_local(operator.sight().origin)
	expect(eye.x > 0.07 and eye.x < 0.2, "the eye is at %.2f m, and the wall at 0.32 m" % eye.x)
	operator.lean = -1.0
	await wait(0.6)
	expect(to_local(operator.sight().origin).x < -0.25, "doesn't lean away from the wall")
	operator.lean = 0.0
	await wait(0.6)
	expect(absf(to_local(operator.sight().origin).x - Operator.EYE_RIGHT) < 0.01, "doesn't come back")


func test_no_leaning_lying_down_or_sprinting() -> void:
	add_floor()
	var lying: Operator = add_operator()
	lying.take_stance(Operator.Stance.PRONE)
	lying.lean = 1.0
	var sprinting: Operator = add_operator(Vector3(5.0, 0.0, 0.0))
	sprinting.sprint = true
	sprinting.move = Vector3.FORWARD
	sprinting.lean = 1.0
	await wait(1.0)
	expect(lying.leaned == 0.0, "leans lying down")
	expect(sprinting.leaned == 0.0, "leans sprinting")


## Hides an operator behind the edge of a wall that starts `gap` in front of it, then leans it out.
func _peek(x: float, weapon: int, stance: Operator.Stance, side: float, gap: float) -> void:
	add_box(Vector3(1.6, 3.0, 0.2), Vector3(x + side * (EDGE_M - 0.8), 1.5, -gap - 0.1))
	var operator: Operator = add_operator(Vector3(x, 0.0, 0.0))
	operator.equip(weapon)
	operator.take_stance(stance)
	operator.aiming = true
	var enemy: Vector3 = to_global(Vector3(x + side * EDGE_M, 1.5, -ENEMY_M))
	operator.aim_at = enemy
	await wait(1.0)
	var what: String = "%s, stance %d, side %d, cover at %.2f m" % [operator.weapon.data.title, stance, side, gap]
	var before: Dictionary[int, int] = _seen(enemy, x)
	expect(before.is_empty(), "%s: shows %s before leaning" % [what, before])
	operator.lean = side
	await wait(1.0)
	var after: Dictionary[int, int] = _seen(enemy, x)
	expect(after.get(Hitbox.Zone.HEAD, 0) > 20, "%s: shows hardly any head: %s" % [what, after])
	expect(not after.has(Hitbox.Zone.TORSO) and not after.has(Hitbox.Zone.LIMB), "%s: shows more than its head: %s" % [what, after])
	var view: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(operator.sight().origin, enemy, 1)
	expect(get_world_3d().direct_space_state.intersect_ray(view).is_empty(), "%s: can't see past the edge" % what)


## What an enemy can hit, as the number of points in a fine grid that land on each kind of zone.
func _seen(enemy: Vector3, x: float) -> Dictionary[int, int]:
	var seen: Dictionary[int, int] = {}
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
	ray.from = enemy
	ray.collision_mask = Bullet.STOPPED_BY
	ray.collide_with_areas = true
	for column: int in 80:
		for row: int in 134:
			ray.to = to_global(Vector3(x + (column - 39.5) * GRID_M, row * GRID_M, 0.0))
			ray.to += (ray.to - ray.from) * 0.05
			var hitbox: Hitbox = get_world_3d().direct_space_state.intersect_ray(ray).get("collider") as Hitbox
			if hitbox:
				seen[hitbox.zone] = seen.get(hitbox.zone, 0) + 1
	return seen
