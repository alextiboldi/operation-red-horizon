class_name Hitbox
extends Area3D
## A part of a body that bullets can hit. It follows its bone, and passes hits on to that body's health.

enum Zone { HEAD, TORSO, LIMB }

@export var zone: Zone = Zone.TORSO

var health: HealthComponent
