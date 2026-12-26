class_name Awareness
extends Control
## Marks around the crosshair that point at every guard who is noticing the player, and at every drone of theirs. They fill up
## as it gets surer, and grow a point once it attacks or calls the guards, so nobody needs to tell the colours apart.

const RADIUS: float = 170.0
const THICKNESS: float = 6.0
const HALF_WIDTH: float = 0.13
const POINTS: int = 8
const EMPTY: Color = Color(0.91, 0.93, 0.9, 0.26)
## Less sure than this isn't worth a mark.
const FAINTEST: float = 0.04

var player: PlayerController
## One for each: its direction from straight ahead, clockwise, how sure it is, and 1 if it attacks.
var signs: Array[Vector3] = []


func _process(_delta: float) -> void:
	signs.clear()
	var operator: Operator = player.operator
	var camera: Transform3D = player.rig.camera.global_transform
	if operator.health.state == HealthComponent.State.UP:
		for guard: EnemyAI in get_tree().get_nodes_in_group("guards"):
			_point_at(guard.global_position(), guard.senses.noticed.get(operator, 0.0) if guard.is_standing() else 0.0, guard.state == EnemyAI.State.COMBAT, camera)
		for sentinel: Sentinel in get_tree().get_nodes_in_group(&"sentinels"):
			_point_at(sentinel.global_position, sentinel.noticed.get(operator, 0.0), sentinel.follows != null, camera)
	queue_redraw()


func _point_at(at: Vector3, sure: float, attacks: bool, camera: Transform3D) -> void:
	if sure > FAINTEST:
		var to: Vector3 = camera.basis.inverse() * (at - camera.origin)
		signs.append(Vector3(atan2(to.x, -to.z), sure, float(attacks)))


func _draw() -> void:
	for sign: Vector3 in signs:
		var angle: float = sign.x - PI / 2.0
		var paint: Color = Markers.color_of(&"unsure").lerp(Markers.color_of(&"sure"), sign.y)
		draw_arc(size / 2.0, RADIUS, angle - HALF_WIDTH, angle + HALF_WIDTH, POINTS, EMPTY, THICKNESS)
		draw_arc(size / 2.0, RADIUS, angle - HALF_WIDTH * sign.y, angle + HALF_WIDTH * sign.y, POINTS, paint, THICKNESS)
		if sign.z > 0.0:
			var out: Vector2 = Vector2.from_angle(angle)
			var base: Vector2 = size / 2.0 + out * (RADIUS + THICKNESS)
			draw_colored_polygon([base + out * 14.0, base + out.orthogonal() * 9.0, base - out.orthogonal() * 9.0], Markers.color_of(&"sure"))
