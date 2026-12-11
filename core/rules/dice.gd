class_name Dice
extends RefCounted
## Seedable dice (PLAN.md, section 6.1).
##
## The rules core never calls randi() directly. Every roll comes from a Dice, so a
## fight can be replayed from a saved seed and tests can be deterministic.
##
## Dice.new(1234)  -> fixed seed. Always the same sequence, and seed 0 is a seed.
## Dice.random()   -> random seed, for real play. Save get_seed() to replay it.

var _rng := RandomNumberGenerator.new()


## A real seed. Every value, including 0, replays the same sequence.
func _init(seed_value: int) -> void:
	_rng.seed = seed_value


## A random seed. Call get_seed() straight away and store it if the run must be
## replayable later.
static func random() -> Dice:
	var dice := Dice.new(0)
	dice._rng.randomize()
	return dice


## The seed this dice started from. Feed it to Dice.new() to replay the run.
func get_seed() -> int:
	return _rng.seed


func d20() -> int:
	return _rng.randi_range(1, 20)


func roll(sides: int) -> int:
	return _rng.randi_range(1, sides)
