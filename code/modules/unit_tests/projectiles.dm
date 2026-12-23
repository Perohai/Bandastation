///Tests all projectiles that none of them are phasing.
/datum/unit_test/projectile_movetypes

/datum/unit_test/projectile_movetypes/Run()
	for(var/obj/projectile/projectile as anything in typesof(/obj/projectile))
		if(initial(projectile.movement_type) & PHASING)
			TEST_FAIL("[projectile] has default movement type PHASING. Piercing projectiles should be done using the projectile piercing system, not movement_types!")

///Shoots a victim with a gun to ensure the gun properly loads and the victim take the correct amount of damage.
/datum/unit_test/gun_go_bang

/datum/unit_test/gun_go_bang/Run()
	// test is for a ballistic gun that starts loaded + chambered
	var/obj/item/gun/ballistic/test_gun = allocate(/obj/item/gun/ballistic/automatic/pistol)
	var/mob/living/carbon/human/victim = allocate(/mob/living/carbon/human/consistent)
	var/mob/living/carbon/human/gunner = allocate(/mob/living/carbon/human/consistent)
	ADD_TRAIT(victim, TRAIT_PIERCEIMMUNE, INNATE_TRAIT) // So the human isn't randomly affected by shrapnel
	test_gun.can_misfire = FALSE //just in case

	var/obj/item/ammo_casing/loaded_casing = test_gun.chambered
	TEST_ASSERT(loaded_casing, "Gun started without round chambered, should be loaded")
	var/obj/projectile/loaded_bullet = loaded_casing.loaded_projectile
	TEST_ASSERT(loaded_bullet, "Ammo casing has no loaded bullet")

	gunner.put_in_hands(test_gun, forced=TRUE)
	gunner.set_combat_mode(FALSE) // just to make sure we know we're not trying to pistol-whip them
	var/expected_damage = loaded_bullet.damage
	loaded_bullet.def_zone = BODY_ZONE_CHEST
	var/did_we_shoot = test_gun.melee_attack_chain(gunner, victim)
	TEST_ASSERT(did_we_shoot, "Gun does not appeared to have successfully fired.")
	TEST_ASSERT_EQUAL(victim.get_brute_loss(), expected_damage, "Victim took incorrect amount of damage, expected [expected_damage], got [victim.get_brute_loss()].")

	var/obj/item/bodypart/expected_part = victim.get_bodypart(BODY_ZONE_CHEST)
	TEST_ASSERT_EQUAL(expected_part.brute_dam, expected_damage, "Intended bodypart took incorrect amount of damage, either it hit another bodypart or armor was incorrectly applied. Expected [expected_damage], got [expected_part.brute_dam].")

/// Keep the test queue separate from the live SSprojectiles singleton.
/datum/controller/subsystem/processing/projectiles/queue_test
	name = "Projectile queue test"
	ss_flags = SS_NO_INIT|SS_NO_FIRE

/datum/controller/subsystem/processing/projectiles/queue_test/New()
	PreInit()

/datum/controller/subsystem/processing/projectiles/queue_test/Destroy()
	// RunQueue keeps links for traversal. Don't let the parent's dequeue() reconnect discarded test nodes.
	queue_prev = null
	queue_next = null
	return ..()

/// Never run the singleton replacement logic when building an isolated queue.
/datum/controller/master/projectile_test/New()
	return

/// A spare tick may resume the middle of the queue without running or unlinking either neighbor.
/datum/unit_test/projectile_spare_tick/Run()
	var/datum/controller/master/controller = allocate(/datum/controller/master/projectile_test)
	var/datum/controller/subsystem/processing/projectiles/before = allocate(/datum/controller/subsystem/processing/projectiles/queue_test)
	var/datum/controller/subsystem/processing/projectiles/flight = allocate(/datum/controller/subsystem/processing/projectiles/queue_test)
	var/datum/controller/subsystem/processing/projectiles/after = allocate(/datum/controller/subsystem/processing/projectiles/queue_test)
	controller.queue_head = before
	controller.queue_tail = after
	before.queue_next = flight
	flight.queue_prev = before
	flight.queue_next = after
	after.queue_prev = flight
	for(var/datum/controller/subsystem/subsystem as anything in list(before, flight, after))
		subsystem.ss_flags = SS_NO_INIT|SS_TICKER
		subsystem.queued_priority = subsystem.priority
		subsystem.state = SS_QUEUED
		controller.queue_priority_count += subsystem.priority

	flight.state = SS_PAUSED
	// A new arrival belongs to the next pass. Restarting from processing would remove this unfired projectile.
	var/obj/projectile/arrival = allocate(/obj/projectile/energy)
	flight.processing = list(arrival)
	flight.currentrun = list(allocate(/obj/projectile/energy))
	for(var/attempt in 1 to 5)
		if(TICK_USAGE < TICK_LIMIT_MC)
			break
		sleep(world.tick_lag)
	var/old_limit = Master.current_ticklimit
	var/result = controller.RunQueue(flight)
	var/flight_limit = controller.current_ticklimit
	Master.current_ticklimit = old_limit
	TEST_ASSERT_EQUAL(result, 1, "The spare pass failed")
	TEST_ASSERT(flight_limit <= TICK_LIMIT_MC, "Spare processing borrowed time beyond the MC budget")
	TEST_ASSERT_EQUAL(flight.times_fired, 1, "The paused flight queue did not finish exactly once")
	TEST_ASSERT(arrival in flight.processing, "The flight queue restarted instead of resuming")
	TEST_ASSERT_EQUAL(before.times_fired + after.times_fired, 0, "A regular subsystem ran during backoff")
	TEST_ASSERT(before.queue_next == after && after.queue_prev == before, "Removing the flight queue broke its neighbors")
	TEST_ASSERT_EQUAL(controller.queue_priority_count, before.priority + after.priority, "Remaining tick weights changed")

/// Exhausting the budget should defer any remaining work, but never schedule an empty resume.
/datum/unit_test/projectile_queue_budget/Run()
	var/datum/controller/subsystem/processing/projectiles/queue = allocate(/datum/controller/subsystem/processing/projectiles/queue_test)
	var/obj/projectile/first = allocate(/obj/projectile/energy)
	var/obj/projectile/second = allocate(/obj/projectile/energy)
	queue.processing = list(first, second)
	queue.state = SS_RUNNING
	var/old_limit = Master.current_ticklimit
	var/paused_with_work
	var/runtime_message
	Master.current_ticklimit = -1
	try
		queue.fire()
		paused_with_work = queue.state == SS_PAUSED && length(queue.currentrun) == 1
		queue.state = SS_RUNNING
		queue.fire(TRUE) // Resume the interrupted pass.
	catch(var/exception/error)
		runtime_message = error.name
	Master.current_ticklimit = old_limit
	TEST_ASSERT_NULL(runtime_message, "Processing the queue raised a runtime")
	TEST_ASSERT(paused_with_work, "A projectile was processed past the tick budget")
	TEST_ASSERT_EQUAL(length(queue.currentrun), 0, "The remaining projectile was not processed")
	TEST_ASSERT_EQUAL(queue.state, SS_RUNNING, "An empty queue would waste the next tick resuming")

/// An unfinished step must retain its distance, then watch only the turf where it came to rest.
/datum/unit_test/projectile_interrupted_move/Run()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/destination = get_step(get_step(origin, EAST), EAST)
	var/obj/item/target = allocate(/obj/item/crowbar, run_loc_floor_top_right)
	var/obj/projectile/shot = allocate(/obj/projectile/energy, origin)
	shot.speed = 0.25
	shot.aim_projectile(target, origin)
	shot.fire(90)
	shot.process()

	var/old_limit = Master.current_ticklimit
	var/old_cap = SSprojectiles.max_pixels_per_tick
	var/runtime_message
	var/turf/intermediate
	var/capped_offset
	// Fit a capped catch-up step and its remainder inside the test room.
	Master.current_ticklimit = -1
	try
		shot.process_movement(2 * ICON_SIZE_ALL)
		intermediate = shot.loc
		Master.current_ticklimit = INFINITY
		SSprojectiles.max_pixels_per_tick = ICON_SIZE_ALL
		shot.process()
		capped_offset = shot.pixel_x
		shot.process()
	catch(var/exception/error)
		runtime_message = error.name
	Master.current_ticklimit = old_limit
	SSprojectiles.max_pixels_per_tick = old_cap
	TEST_ASSERT_NULL(runtime_message, "Resuming projectile movement raised a runtime")
	TEST_ASSERT_EQUAL(intermediate, get_step(origin, EAST), "Movement continued past the tick budget")
	TEST_ASSERT_EQUAL(capped_offset, -ICON_SIZE_X / 2, "The first catch-up step exceeded its distance cap")
	TEST_ASSERT_EQUAL(shot.loc, destination, "Unused distance was lost after a partial move")
	TEST_ASSERT_EQUAL(shot.pixel_x, 0, "The resumed movement did not end at the tile center")
	TEST_ASSERT_EQUAL(shot.range, shot.maximum_range - 2, "Range was charged twice or not at all")

	shot.process()
	// Revisit the old turf. A stale subscription would register the same signal twice.
	shot.forceMove(origin)
	shot.process()
	shot.forceMove(destination)
	shot.process()
	var/obj/projectile/other = allocate(/obj/projectile/energy, origin)
	other.forceMove(destination)
	TEST_ASSERT(!shot.deletion_queued, "An unrelated non-dense object intercepted the projectile")
	target.forceMove(destination)
	TEST_ASSERT(shot.impacted[target.weak_reference], "The original non-dense target entered the projectile's turf without being hit")

/// Homing includes the target's pixel offset even when both objects share a turf.
/datum/unit_test/projectile_homing_offset/Run()
	var/obj/item/target = allocate(/obj/item/crowbar)
	var/obj/projectile/shot = allocate(/obj/projectile/energy)
	shot.set_angle(0)
	shot.set_homing_target(target)
	shot.homing_turn_speed = 90
	target.pixel_x = -4
	shot.homing_offset_x = -4
	shot.homing_offset_y = 8
	shot.process_homing()
	TEST_ASSERT_EQUAL(round(shot.angle, 1), -45, "Homing lost the combined pixel offset")
	target.pixel_x = 4
	target.pixel_y = -8
	shot.process_homing()
	TEST_ASSERT_EQUAL(shot.angle, 0, "Homing changed direction at coincident coordinates")

/// Projectiles can share a tile unless a component explicitly blocks their crossing.
/datum/unit_test/projectile_crossing/Run()
	var/turf/destination = get_step(run_loc_floor_bottom_left, EAST)
	var/obj/projectile/occupant = allocate(/obj/projectile/energy, destination)
	var/obj/projectile/incoming = allocate(/obj/projectile/energy)
	TEST_ASSERT(incoming.Move(destination, EAST), "Two non-dense projectiles should share a tile")
	incoming.forceMove(run_loc_floor_bottom_left)
	RegisterSignal(occupant, COMSIG_MOVABLE_CROSS, PROC_REF(block_crossing))
	TEST_ASSERT(!incoming.Move(destination, EAST), "The projectile bypassed a crossing listener")

/datum/unit_test/projectile_crossing/proc/block_crossing(datum/source, atom/movable/arriving)
	SIGNAL_HANDLER
	return COMPONENT_BLOCK_CROSS

/// Empty casings remain individual items. Either side can still veto crossing the pile.
/datum/unit_test/spent_casing_crossing/Run()
	var/turf/destination = get_step(run_loc_floor_bottom_left, EAST)
	var/obj/item/ammo_casing/casing = allocate(/obj/item/ammo_casing/c9mm, destination)
	QDEL_NULL(casing.loaded_projectile)
	for(var/i in 1 to 12)
		allocate(/obj/item/ammo_casing/spent, destination)
	var/obj/projectile/shot = allocate(/obj/projectile/energy)
	var/mob/living/carbon/human/walker = allocate(/mob/living/carbon/human/consistent)
	TEST_ASSERT(shot.Move(destination, EAST), "A spent casing intercepted the projectile")
	TEST_ASSERT_NULL(shot.select_target(destination), "Floor clutter became an unintended target")
	shot.original = casing
	TEST_ASSERT_EQUAL(shot.select_target(destination), casing, "An explicitly selected casing was skipped")
	shot.original = null
	TEST_ASSERT_EQUAL(shot.select_target(destination, casing), casing, "A casing that blocked the move was skipped")
	shot.forceMove(run_loc_floor_bottom_left)
	TEST_ASSERT(walker.Move(destination, EAST), "A spent casing blocked a walking mob")
	walker.forceMove(run_loc_floor_bottom_left)
	TEST_ASSERT_EQUAL(casing.loc, destination, "Movement displaced a spent casing")

	RegisterSignal(walker, COMSIG_MOVABLE_CROSS_OVER, PROC_REF(block_crossing))
	TEST_ASSERT(!casing.Cross(walker), "The casing ignored the mover's crossing listener")
	RegisterSignal(shot, COMSIG_MOVABLE_CAN_PASS_THROUGH, PROC_REF(refuse_passage))
	TEST_ASSERT(!casing.Cross(shot), "The casing ignored the projectile's custom passability")
	UnregisterSignal(shot, COMSIG_MOVABLE_CAN_PASS_THROUGH)
	RegisterSignal(casing, COMSIG_MOVABLE_CROSS, PROC_REF(block_crossing))
	TEST_ASSERT(!shot.Move(destination, EAST), "The projectile bypassed a listener on the casing")

/datum/unit_test/spent_casing_crossing/proc/block_crossing(datum/source, atom/movable/other)
	SIGNAL_HANDLER
	return COMPONENT_BLOCK_CROSS

/datum/unit_test/spent_casing_crossing/proc/refuse_passage(datum/source, atom/blocker, movement_dir)
	SIGNAL_HANDLER
	return COMSIG_COMPONENT_REFUSE_PASSAGE

/// A direction change on the first boundary applies to the remaining distance within the same update.
/datum/unit_test/projectile_mid_step_turn/Run()
	var/obj/projectile/shot = allocate(/obj/projectile/energy)
	shot.speed = 0.25
	shot.fire(90)
	RegisterSignal(shot, COMSIG_PROJECTILE_MOVE_PROCESS_STEP, PROC_REF(turn_north))
	shot.process_movement(ICON_SIZE_ALL)
	// If the first boundary consumed the tick budget, finish the other half from the saved distance.
	shot.process()
	var/turf/expected = get_step(run_loc_floor_bottom_left, NORTHEAST)
	TEST_ASSERT_EQUAL(shot.loc, expected, "Movement kept using the previous direction after a turn")
	TEST_ASSERT_EQUAL(shot.pixel_x, -ICON_SIZE_X / 2, "Unexpected horizontal offset after the turn")
	TEST_ASSERT_EQUAL(shot.pixel_y, -ICON_SIZE_Y / 2, "Unexpected vertical offset after the turn")

/datum/unit_test/projectile_mid_step_turn/proc/turn_north(obj/projectile/shot)
	SIGNAL_HANDLER
	shot.set_angle(0)
