extends Node
## Events that strangers care about. Everything else connects directly.

## Something made a noise that carries this far, in metres. `maker` is null when nobody in particular did,
## as with an explosion.
@warning_ignore("unused_signal")
signal sound_made(sound_position: Vector3, radius: float, maker: Operator)
## Something blew up, and hurt everyone within this many metres.
@warning_ignore("unused_signal")
signal exploded(at: Vector3, radius: float)
