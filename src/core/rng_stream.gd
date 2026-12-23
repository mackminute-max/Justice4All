extends RefCounted
## Seeded random stream (SplitMix64, seeded through FNV-1a of the stream label).
## Godot documents its own generator as an implementation detail, so saved seeds use this one.

const GAMMA := -7046029254386353131
const MIX_A := -4658895280553007687
const MIX_B := -7723592293110705685
const FNV_OFFSET := -3750763034362895579
const FNV_PRIME := 1099511628211

var state: int
var draws := 0


func _init(run_seed: int, label: String) -> void:
	var hashed := FNV_OFFSET
	for byte in label.to_utf8_buffer():
		hashed = (hashed ^ byte) * FNV_PRIME
	state = _mix(run_seed + GAMMA) ^ hashed


func next() -> int:
	draws += 1
	state += GAMMA
	return _mix(state)


## Uniform integer from 0 to size - 1.
func below(size: int) -> int:
	assert(size > 0)
	var span := 1 << 32
	var limit := span - span % size
	var value := next() & 0xFFFFFFFF
	while value >= limit:
		value = next() & 0xFFFFFFFF
	return value % size


func d10() -> int:
	return below(10) + 1


static func _mix(value: int) -> int:
	value = (value ^ _shift(value, 30)) * MIX_A
	value = (value ^ _shift(value, 27)) * MIX_B
	return value ^ _shift(value, 31)


## Logical right shift. GDScript's >> keeps the sign.
static func _shift(value: int, bits: int) -> int:
	return (value >> bits) & ((1 << (64 - bits)) - 1)
