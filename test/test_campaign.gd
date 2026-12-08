extends GutTest
## Campaign progress: unlocking levels in order, saving and loading.

const CampaignScript = preload("res://campaign.gd")
const SAVE := "user://test_campaign_save.cfg"

var c


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	c = autofree(CampaignScript.new())
	c.save_path = SAVE


func after_all() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func test_only_the_first_level_is_unlocked_at_the_start() -> void:
	assert_true(c.is_unlocked(0))
	assert_false(c.is_unlocked(1))
	assert_false(c.is_cleared(0))


func test_winning_a_level_unlocks_the_next() -> void:
	c.complete(0)
	assert_true(c.is_cleared(0))
	assert_true(c.is_unlocked(1))
	assert_false(c.is_unlocked(2))


func test_replaying_an_old_level_does_not_lock_anything() -> void:
	c.complete(0)
	c.complete(1)
	c.complete(0)
	assert_eq(c.cleared, 2)
	assert_true(c.is_unlocked(2))


func test_progress_is_capped_at_the_last_level() -> void:
	for i in c.level_count():
		c.complete(i)
	assert_eq(c.cleared, c.level_count())
	assert_true(c.is_unlocked(c.level_count() - 1))
	assert_false(c.is_unlocked(c.level_count()), "no level past the last one")


func test_progress_survives_a_restart() -> void:
	c.complete(0)
	c.complete(1)
	var again = autofree(CampaignScript.new())
	again.save_path = SAVE
	again.load_progress()
	assert_eq(again.cleared, 2)


func test_reset_locks_everything_again() -> void:
	c.complete(0)
	c.reset()
	assert_eq(c.cleared, 0)
	assert_false(c.is_unlocked(1))


func test_has_next() -> void:
	c.level = 0
	assert_true(c.has_next())
	c.level = c.level_count() - 1
	assert_false(c.has_next())
