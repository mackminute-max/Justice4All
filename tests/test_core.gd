extends "res://tests/suite.gd"

const Contest := preload("res://src/core/contest.gd")
const RngStream := preload("res://src/core/rng_stream.gd")


func test_every_die_pair_matches_the_document() -> void:
	for expected: Array in [[0, 45, 10, 45, 10], [2, 64, 8, 28, 21]]:
		var counts := [0, 0, 0, 0]
		for a in range(1, 11):
			for b in range(1, 11):
				var margin: int = a + expected[0] - b
				counts[0] += int(margin > 0)
				counts[1] += int(margin == 0)
				counts[2] += int(margin < 0)
				counts[3] += int(margin >= 6)
		equal(counts, expected.slice(1), "advantage %d" % expected[0])
		equal(roundi(Contest.chance_at_least(expected[0], 1) * 100), expected[1], "exact chance")


func test_band_boundaries() -> void:
	var expected := {-9: "unresolved", -5: "unresolved", -4: "uncertain", -1: "uncertain", 0: "inconclusive",
			1: "probable", 2: "probable", 3: "strong", 5: "strong", 6: "conclusive"}
	for margin: int in expected:
		equal(Contest.band(margin), expected[margin], "margin %d" % margin)


func test_streams_repeat_and_stay_separate() -> void:
	var a := RngStream.new(42, "court.v1")
	var b := RngStream.new(42, "court.v1")
	var other := RngStream.new(42, "rewards.v1")
	var first := range(20).map(func(_i: int) -> int: return a.d10())
	equal(range(20).map(func(_i: int) -> int: return b.d10()), first, "same seed and label")
	ok(range(20).map(func(_i: int) -> int: return other.d10()) != first, "labels give different rolls")


func test_stream_matches_reference_values() -> void:
	# Independent SplitMix64 implementation. A change here breaks every saved seed.
	var stream := RngStream.new(42, "court.v1")
	equal([stream.next(), stream.next()], REFERENCE, "first two values")


func test_d10_is_even() -> void:
	var stream := RngStream.new(3, "dice")
	var counts := {}
	for i in 50000:
		var roll := stream.d10()
		counts[roll] = counts.get(roll, 0) + 1
	equal(counts.size(), 10, "faces")
	for face: int in counts:
		ok(face >= 1 and face <= 10 and absi(counts[face] - 5000) < 350, "face %d came up %d" % [face, counts[face]])


const REFERENCE := [-4831145382392612934, -8439408413586377698]
