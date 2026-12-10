/// Regression coverage for freight payload identity, seals and multi-tile occupancy.
/datum/unit_test/overmap_freight/Run()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/east = get_step(origin, EAST)
	var/turf/far_east = get_step(east, EAST)
	TEST_ASSERT_NOTNULL(far_east, "Freight test requires three contiguous cells.")
	TEST_ASSERT_EQUAL(overmap_freight_reward("crate"), 500, "Standard freight reward.")
	TEST_ASSERT_EQUAL(overmap_freight_reward("heavy"), 1200, "Heavy freight reward.")
	TEST_ASSERT_EQUAL(overmap_freight_reward("passenger"), 800, "Passenger reward.")
	TEST_ASSERT_EQUAL(overmap_freight_reward("invalid"), 0, "Unknown contract kinds must not grant money.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(100), 5, "Excellent standing unlocks five offers.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(80), 5, "The highest offer tier begins at 80.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(60), 4, "Good standing unlocks four offers.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(50), 3, "Neutral standing unlocks three offers.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(20), 2, "Poor standing retains two offers.")
	TEST_ASSERT_EQUAL(overmap_freight_offer_count(0), 1, "Even hostile standing retains one basic offer.")
	TEST_ASSERT(overmap_freight_is_corporation("Nanotrasen"), "Mapped corporations have independent reputation.")
	TEST_ASSERT(!overmap_freight_is_corporation("All American Diner"), "Non-corporate destinations do not get a corporate standing.")
	var/obj/structure/closet/crate/freight_contract/crate = allocate(/obj/structure/closet/crate/freight_contract, origin)
	TEST_ASSERT(freight_payload_at(crate, origin), "The exact crate is selectable at its location.")
	TEST_ASSERT(!freight_payload_at(crate, east), "An adjacent tile cannot deliver this crate.")
	TEST_ASSERT(!overmap_freight_clear_tile(origin), "An occupied tile must reject new freight.")
	crate.after_open(null, TRUE)
	TEST_ASSERT(crate.seal_broken, "Opening a crate permanently breaks its seal.")
	qdel(crate)
	var/obj/structure/shipping_container/freight_contract/container = allocate(/obj/structure/shipping_container/freight_contract, origin)
	TEST_ASSERT_EQUAL(container.bound_width, 96, "Container must occupy three tiles horizontally.")
	TEST_ASSERT_EQUAL(container.bound_height, 32, "Container must occupy one tile vertically.")
	TEST_ASSERT(freight_payload_at(container, origin), "The container anchor must be selectable.")
	TEST_ASSERT(freight_payload_at(container, east), "The middle cell must select the same container.")
	TEST_ASSERT(freight_payload_at(container, far_east), "The final cell must select the same container.")
	TEST_ASSERT(!overmap_freight_clear_tile(far_east), "A container must reserve all three cells.")
	qdel(container)

/// Use the actual navigation and native shuttle fixtures rather than a fake freight model.
/datum/unit_test/overmap_docking/freight_lifecycle/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	TEST_ASSERT(contract.check_validity(), "The initial contract must be on its own hull.")
	crate.after_open(null, TRUE)
	TEST_ASSERT_EQUAL(contract.status, "failed", "Opening must fail without a console.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "One broken seal costs fifteen standing.")
	TEST_ASSERT(!contract.fail("Duplicate failure"), "A failure cannot be applied twice.")
	TEST_ASSERT(!contract.complete(), "A failed contract cannot pay out.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "Repeated callbacks cannot reduce standing twice.")
	TEST_ASSERT(!contract.deadline_timer && !contract.audit_timer && contract.history_timer, "Only history cleanup survives a terminal state.")
	qdel(crate)

	var/obj/structure/closet/crate/freight_contract/lost = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/lost_contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, lost)
	lost.forceMove(get_turf(bay))
	TEST_ASSERT_EQUAL(lost_contract.status, "failed", "Direct removal must fail immediately even without a console.")
	qdel(lost)
	var/obj/structure/closet/crate/freight_contract/destroyed = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/destroyed_contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, destroyed)
	qdel(destroyed)
	TEST_ASSERT_EQUAL(destroyed_contract.status, "failed", "QDELETING must fail the contract.")
	var/obj/structure/closet/crate/freight_contract/late = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/late_contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Donk Co.", "Nanotrasen", "crate", 500, late)
	deltimer(late_contract.deadline_timer)
	late_contract.deadline_timer = addtimer(CALLBACK(late_contract, TYPE_PROC_REF(/datum/overmap_freight_contract, expire)), 1, TIMER_STOPPABLE)
	sleep(2 SECONDS)
	TEST_ASSERT_EQUAL(late_contract.status, "failed", "The actual deadline callback runs without any UI polling.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Donk Co."), 35, "Standing belongs to the issuing corporation.")
	qdel(late)

/// Passenger treatment and real death/movement events must not depend on a cargo console.
/datum/unit_test/overmap_docking/freight_passenger/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_turf(ship)
	var/obj/machinery/sleeper/medical = allocate(__IMPLIED_TYPE__, origin)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	passenger.forceMove(medical)
	TEST_ASSERT(contract.check_validity(), "A passenger inside onboard medical machinery remains valid.")
	TEST_ASSERT_EQUAL(contract.status, "active", "Treatment is not a material-cargo seal violation.")
	var/datum/export_report/report = export_single_item(passenger, dry_run = FALSE, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += report
	TEST_ASSERT(!QDELETED(passenger) && !length(report.total_value), "Generated passengers cannot be sold or deleted as unsold export.")
	passenger.death()
	TEST_ASSERT_EQUAL(contract.status, "failed", "Death must fail immediately inside medical machinery.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "Death changes standing once.")

/// Existing native relocation must preserve an intact crate.
/datum/unit_test/overmap_docking/freight_native_relocation/Run()
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crate.anchored = TRUE
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	TEST_ASSERT(navigation.set_engines_running(TRUE), "Fixture propulsion is required.")
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "Native docking must complete.")
	TEST_ASSERT(overmap_freight_physical_dock(navigation), "Native and chart berth ownership must agree.")
	TEST_ASSERT(contract.check_validity(), "Native relocation must not fail the cargo.")
	TEST_ASSERT(navigation.depart(instant = TRUE), "Native departure must complete.")
	TEST_ASSERT(!overmap_freight_physical_dock(navigation), "Departed hulls cannot trade at their former berth.")
	TEST_ASSERT(contract.check_validity(), "The crate remains aboard after departure.")
	TEST_ASSERT(contract.complete(), "A valid delivery changes state once.")
	TEST_ASSERT(!contract.complete(), "A completed contract cannot complete twice.")
	TEST_ASSERT_EQUAL(ship.overmap_ship.freight_reputation_for("Nanotrasen"), 60, "Completion rewards ten standing exactly once.")

/// Per-corporation stable offers, route filtering, and independent reservation accounting.
/datum/unit_test/overmap_docking/freight_offers/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/list/first_board = entity.freight_board("Nanotrasen")
	var/list/other_board = entity.freight_board("Donk Co.")
	TEST_ASSERT(first_board != other_board, "Each corporation owns a separate board.")
	TEST_ASSERT(entity.freight_board("Nanotrasen") == first_board, "Returning to a corporation must not reroll its board.")
	entity.freight_reputation["Nanotrasen"] = 0
	var/list/visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	TEST_ASSERT_EQUAL(length(visible), 1, "Hostile standing still has a viable route.")
	var/list/basic = visible[1]
	TEST_ASSERT_EQUAL(basic["kind"], "crate", "The recovery offer is guaranteed ordinary freight.")
	TEST_ASSERT_EQUAL(basic["destination"], "Donk Co.", "Unavailable destinations must be hidden.")
	visible = entity.visible_freight_offers("Nanotrasen", list("WitherVit"))
	TEST_ASSERT_EQUAL(length(visible), 1, "A changed route does not require a new board.")
	TEST_ASSERT(entity.freight_board("Nanotrasen") == first_board, "Route changes must preserve board identity.")
	entity.freight_reputation["Nanotrasen"] = 100
	var/list/pool = first_board["offers"]
	var/list/passenger_offer
	for(var/list/offer as anything in pool)
		if(offer["kind"] == "passenger")
			passenger_offer = offer
			break
	TEST_ASSERT_NOTNULL(passenger_offer, "The candidate pool includes passengers.")
	var/turf/origin = get_turf(ship)
	var/turf/other = get_step(origin, NORTH)
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", passenger_offer, origin), "Passenger polling reserves the tile and slot.")
	TEST_ASSERT(entity.freight_pending, "Only one passenger poll may be pending.")
	TEST_ASSERT(!entity.reserve_freight_offer("Nanotrasen", basic, origin), "A second operation cannot take a reserved tile.")
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", basic, other), "Ordinary freight at another tile remains independent.")
	TEST_ASSERT_EQUAL(length(entity.freight_reservations), 2, "Both reservations count toward the ship limit.")
	entity.release_freight_offer(passenger_offer["id"], FALSE)
	TEST_ASSERT(!entity.freight_pending && entity.freight_passenger_retry_at > world.time, "Failed passenger polls receive a separate cooldown.")
	TEST_ASSERT(!entity.reserve_freight_offer("Nanotrasen", passenger_offer, origin), "The passenger cooldown prevents spam.")
	var/list/old_reservation = entity.freight_reservations[basic["id"]]
	var/old_token = old_reservation["token"]
	entity.release_freight_offer(basic["id"], TRUE)
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", basic, origin), "Ordinary freight is not affected by passenger cooldown.")
	entity.release_freight_offer(basic["id"], FALSE, old_token)
	TEST_ASSERT(entity.freight_reservations[basic["id"]], "A stale asynchronous completion cannot release a newer reservation.")
	entity.release_freight_offer(basic["id"], TRUE)
	TEST_ASSERT(entity.consume_freight_offer("Nanotrasen", basic["id"]), "A consumed offer cannot be accepted again.")
	TEST_ASSERT(!entity.consume_freight_offer("Nanotrasen", basic["id"]), "The same offer cannot be consumed twice.")
	TEST_ASSERT_EQUAL(length(entity.freight_reservations), 0, "Release must leave no reserved slots.")

/// Real crew assignments, not mere presence or ID access, authorize ship contract operation.
/datum/unit_test/overmap_docking/freight_crew/Run()
	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/mob/living/carbon/human/consistent/stranger = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crew.mind_initialize()
	stranger.mind_initialize()
	ship.record_away_crew(crew.mind)
	TEST_ASSERT(overmap_freight_crew_member(crew.mind, ship), "The ship's assigned crew can operate freight.")
	TEST_ASSERT(!overmap_freight_crew_member(stranger.mind, ship), "A stranger on the deck is not crew.")
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(__IMPLIED_TYPE__, get_turf(ship))
	TEST_ASSERT(console.hull_contains(get_turf(ship), ship), "The ship's own deck belongs to its hull.")
	TEST_ASSERT(!console.hull_contains(get_turf(bay), ship), "An unrelated area at the same z-level is not part of the hull.")
	console.session_hull_ref = WEAKREF(ship)
	TEST_ASSERT_EQUAL(console.get_hull(), ship, "A valid pinned hull is retained.")
	console.forceMove(get_turf(bay))
	TEST_ASSERT(!console.get_hull(), "A pinned console outside its hull cannot silently rebind.")
	console.current_user = crew
	console.remove_eye_control(crew)
	TEST_ASSERT(!console.current_user && !console.session_hull_ref && !console.session_camera_ref, "Cleanup releases the session with no client.")

/// Export and integrity hooks are tested against the actual cargo API.
/datum/unit_test/overmap_docking/freight_export_damage/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	var/datum/export_report/estimate = export_item_and_contents(crate, dry_run = TRUE, delete_unsold = FALSE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += estimate
	TEST_ASSERT_EQUAL(length(estimate.total_value), 0, "Contract crates cannot be recycled for credits.")
	var/datum/export_report/actual = export_item_and_contents(crate, dry_run = FALSE, delete_unsold = TRUE)
	allocated += actual
	TEST_ASSERT_EQUAL(length(actual.total_value), 0, "Ordinary export cannot pay for contract cargo.")
	TEST_ASSERT_EQUAL(contract.status, "failed", "The native unsold deletion policy triggers a contract failure.")
	var/obj/structure/shipping_container/freight_contract/heavy = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/heavy_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Donk Co.", "Nanotrasen", "heavy", 1200, heavy)
	heavy.update_integrity(heavy.max_integrity * 0.75)
	TEST_ASSERT_EQUAL(heavy_contract.status, "active", "Minor damage does not destroy a heavy contract.")
	heavy.update_integrity(heavy.max_integrity * 0.5)
	TEST_ASSERT_EQUAL(heavy_contract.status, "failed", "Critical damage fails through the integrity signal.")

/// The upper deck is discovered through actual native deck ownership, not the mobile marker's z.
/datum/unit_test/overmap_carrier_multideck/freight_camera/Run()
	var/turf/upper = get_turf(upper_helm)
	TEST_ASSERT_NOTEQUAL(upper.z, host_ship.z, "The fixture needs a separate upper deck.")
	var/obj/machinery/camera/freight_contract/camera = allocate(__IMPLIED_TYPE__, upper)
	var/obj/machinery/computer/camera_advanced/freight_contract/first = allocate(__IMPLIED_TYPE__, upper)
	var/obj/machinery/computer/camera_advanced/freight_contract/second = allocate(__IMPLIED_TYPE__, upper)
	camera.cargo_link = "unit_test_freight"
	first.cargo_link = camera.cargo_link
	second.cargo_link = camera.cargo_link
	TEST_ASSERT(first.hull_contains(camera, host_ship), "The upper-deck freight camera belongs to its actual hull.")
	TEST_ASSERT(first.camera_covers(upper, host_ship, camera, TRUE), "Fresh visibility accepts the camera's own upper-deck tile.")
	TEST_ASSERT(!first.camera_covers(get_turf(host_ship), host_ship, camera, TRUE), "The lower deck is not visible through the upper-deck camera.")
	first.get_cached_camera_view(camera)
	var/cache_until = camera.freight_cached_until
	var/cached_view = camera.freight_cached_view
	second.get_cached_camera_view(camera)
	TEST_ASSERT_EQUAL(camera.freight_cached_until, cache_until, "Two consoles must reuse one display cache in the same interval.")
	TEST_ASSERT(camera.freight_cached_view == cached_view, "The second console must reuse the existing view list.")
	camera.freight_cached_until = 0
	second.get_cached_camera_view(camera)
	TEST_ASSERT(camera.freight_cached_until > world.time, "The shared display cache expires and rebuilds.")

/// Only the camera's sight response is controlled. All hull and tile checks are real.
/obj/machinery/camera/freight_contract/unit_test_visibility
	var/alist/test_sight = alist()

/obj/machinery/camera/freight_contract/unit_test_visibility/can_see()
	return test_sight.Copy()

/datum/unit_test/overmap_docking/freight_visibility/Run()
	var/turf/origin = get_turf(ship)
	var/turf/target = get_step(origin, NORTH)
	var/obj/machinery/camera/freight_contract/unit_test_visibility/camera = allocate(__IMPLIED_TYPE__, origin)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(__IMPLIED_TYPE__, origin)
	camera.test_sight += target
	TEST_ASSERT(console.camera_covers(target, ship, camera), "Initially the target appears in the cached view.")
	camera.test_sight = alist()
	TEST_ASSERT(console.camera_covers(target, ship, camera), "The display may retain the one-second snapshot.")
	TEST_ASSERT(!console.camera_covers(target, ship, camera, TRUE), "Critical operations must reject the target using current sight.")

/datum/unit_test/overmap_docking/freight_nested_removal/Run()
	var/turf/origin = get_turf(ship)
	var/obj/machinery/sleeper/medical = allocate(__IMPLIED_TYPE__, origin)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	passenger.forceMove(medical)
	TEST_ASSERT(contract.check_validity(), "Onboard treatment must remain valid.")
	medical.forceMove(get_turf(bay))
	sleep(4 SECONDS)
	TEST_ASSERT_EQUAL(contract.status, "failed", "Periodic audit must detect a passenger carried outside by medical equipment without UI or direct passenger movement.")
