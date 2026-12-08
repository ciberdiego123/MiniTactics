extends GutTest
## Monster decisions (enemy_choice): who to heal, who to hit and with which spell.

const H = preload("res://test/helpers.gd")

var m


func before_each() -> void:
	m = autofree(H.new_game())


func test_attacks_the_weakest_hero_in_range() -> void:
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"])
	H.add_unit(m, "Tough", 0, Vector2i(6, 5), ["Slash"], 40)
	var weak = H.add_unit(m, "Weak", 0, Vector2i(5, 6), ["Slash"], 10)
	assert_eq(m.enemy_choice(foe), ["Bite", weak])


func test_ignores_heroes_out_of_range() -> void:
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"])
	var near = H.add_unit(m, "Near", 0, Vector2i(6, 5), ["Slash"], 40)
	H.add_unit(m, "Far", 0, Vector2i(9, 9), ["Slash"], 5)
	assert_eq(m.enemy_choice(foe), ["Bite", near])


func test_nothing_to_do_without_targets_or_ap() -> void:
	var foe = H.add_unit(m, "Foe", 1, Vector2i(5, 5), ["Bite"])
	H.add_unit(m, "Far", 0, Vector2i(9, 9))
	assert_eq(m.enemy_choice(foe), [])
	var near = H.add_unit(m, "Near", 0, Vector2i(5, 4))
	foe.ap = 2
	assert_eq(m.enemy_choice(foe), [], "Bite costs 3 AP")
	foe.ap = 3
	assert_eq(m.enemy_choice(foe), ["Bite", near])


func test_healer_heals_the_most_hurt_ally_first() -> void:
	var shaman = H.add_unit(m, "Shaman", 1, Vector2i(5, 5), ["Hex", "Tribal Mend"])
	var a = H.add_unit(m, "A", 1, Vector2i(6, 5), ["Bite"], 30)
	var b = H.add_unit(m, "B", 1, Vector2i(5, 7), ["Bite"], 30)
	H.add_unit(m, "Hero", 0, Vector2i(5, 3))
	a.hp = 20
	b.hp = 12
	assert_eq(m.enemy_choice(shaman), ["Tribal Mend", b])


func test_healer_attacks_when_nobody_needs_healing() -> void:
	var shaman = H.add_unit(m, "Shaman", 1, Vector2i(5, 5), ["Hex", "Tribal Mend"])
	var a = H.add_unit(m, "A", 1, Vector2i(6, 5), ["Bite"], 30)
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 3))
	a.hp = 28  # only 2 missing: not worth a heal
	assert_eq(m.enemy_choice(shaman), ["Hex", hero])


func test_picks_the_strongest_spell_it_can_cast() -> void:
	var king = H.add_unit(m, "King", 1, Vector2i(5, 5), ["Bite", "Slam"])
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 6))
	assert_eq(m.enemy_choice(king), ["Slam", hero])
	king.ap = 3
	assert_eq(m.enemy_choice(king), ["Bite", hero], "falls back to Bite when Slam is too expensive")


func test_main_attack_is_the_first_damage_spell() -> void:
	var shaman = H.add_unit(m, "Shaman", 1, Vector2i(5, 5), ["Tribal Mend", "Hex"])
	assert_eq(m.attack_spell(shaman), "Hex")


func test_nearest_foe_works_for_both_sides() -> void:
	var hero = H.add_unit(m, "Hero", 0, Vector2i(0, 0))
	var near = H.add_unit(m, "Near", 1, Vector2i(2, 0))
	H.add_unit(m, "Far", 1, Vector2i(9, 9))
	assert_same(m.nearest_foe(hero), near)
	assert_same(m.nearest_foe(near), hero)


# ---------------------------------------------------------------- phase 2 behaviours

func test_monsters_need_line_of_sight() -> void:
	var archer = H.add_unit(m, "Archer", 1, Vector2i(2, 5), ["Bone Arrow"])
	H.add_unit(m, "Hero", 0, Vector2i(6, 5))
	m.obstacles[Vector2i(4, 5)] = "rock"
	assert_eq(m.enemy_choice(archer), [])


func test_shaman_shields_an_ally_a_hero_is_next_to() -> void:
	var shaman = H.add_unit(m, "Shaman", 1, Vector2i(5, 5), ["Ward"])
	var ally = H.add_unit(m, "Ally", 1, Vector2i(5, 7), ["Bite"])
	H.add_unit(m, "Hero", 0, Vector2i(5, 8))
	assert_eq(m.enemy_choice(shaman), ["Ward", ally])
	m.add_status(ally, "shield", 6, 2)
	assert_eq(m.enemy_choice(shaman), [], "already shielded")


func test_beetle_only_detonates_next_to_heroes() -> void:
	var tick = H.add_unit(m, "Tick", 1, Vector2i(5, 5), ["Detonate"])
	var hero = H.add_unit(m, "Hero", 0, Vector2i(5, 8))
	assert_eq(m.enemy_choice(tick), [])
	hero.pos = Vector2i(6, 6)
	assert_eq(m.enemy_choice(tick), ["Detonate", tick])


func test_beetle_does_not_blow_up_its_friends_for_nothing() -> void:
	var tick = H.add_unit(m, "Tick", 1, Vector2i(5, 5), ["Detonate"])
	H.add_unit(m, "Hero", 0, Vector2i(5, 6))
	H.add_unit(m, "F1", 1, Vector2i(4, 4))
	H.add_unit(m, "F2", 1, Vector2i(6, 4))
	assert_eq(m.enemy_choice(tick), [], "1 hero vs 2 friends")


func test_slam_prefers_hitting_two_heroes() -> void:
	var king = H.add_unit(m, "King", 1, Vector2i(5, 5), ["Slam"])
	king.spells = ["Bite", "Slam"]
	var a = H.add_unit(m, "A", 0, Vector2i(5, 6), ["Slash"], 10)
	H.add_unit(m, "B", 0, Vector2i(4, 6), ["Slash"], 40)
	# Slam on A also catches B; Bite would only hit one hero.
	assert_eq(m.enemy_choice(king), ["Slam", a])


func test_skeleton_backs_away_after_shooting() -> void:
	var skel = m.make_unit("skeleton", "Skel", Vector2i(5, 5))
	m.add_unit(skel)
	H.add_unit(m, "Hero", 0, Vector2i(5, 8))
	m.compute_reach(skel)
	var goal: Vector2i = m.best_move(skel, "kite", true)
	assert_gt(m.dist(goal, Vector2i(5, 8)), 3, "moves further away")


func test_skeleton_keeps_its_distance_when_closing_in() -> void:
	var skel = m.make_unit("skeleton", "Skel", Vector2i(0, 0))
	m.add_unit(skel)
	H.add_unit(m, "Hero", 0, Vector2i(5, 3))
	m.compute_reach(skel)
	var goal: Vector2i = m.best_move(skel, "kite", false)
	assert_between(m.dist(goal, Vector2i(5, 3)), 3, 6, "in bow range, not next to the hero")


func test_beetle_runs_next_to_the_heroes() -> void:
	var tick = m.make_unit("beetle", "Tick", Vector2i(5, 2))
	m.add_unit(tick)
	H.add_unit(m, "A", 0, Vector2i(5, 6))
	H.add_unit(m, "B", 0, Vector2i(6, 6))
	m.compute_reach(tick)
	var goal: Vector2i = m.best_move(tick, "bomber", false)
	assert_eq(goal, Vector2i(5, 5), "next to both heroes (diagonals count)")
