/// Regression coverage for freight payload identity, seals and multi-tile occupancy.
/datum/unit_test/overmap_freight/Run()
	var/turf/origin = run_loc_floor_bottom_left
	var/turf/east = get_step(origin, EAST)
	var/turf/far_east = get_step(east, EAST)
	TEST_ASSERT_NOTNULL(far_east, "Freight test requires three contiguous cells.")
	var/obj/structure/closet/crate/freight_contract/crate = allocate(/obj/structure/closet/crate/freight_contract, origin)
	TEST_ASSERT(isnull(crate.material_drop) && !crate.material_drop_amount, "A contract crate must not yield free materials when deconstructed.")
	TEST_ASSERT(freight_payload_at(crate, origin), "The exact crate is selectable at its location.")
	TEST_ASSERT(!freight_payload_at(crate, east), "An adjacent tile cannot deliver this crate.")
	TEST_ASSERT(!overmap_freight_clear_tile(origin), "An occupied tile must reject new freight.")
	var/datum/export_report/crate_export_report = export_single_item(crate, dry_run = FALSE, delete_unsold = TRUE)
	allocated += crate_export_report
	TEST_ASSERT(!QDELETED(crate), "A freight contract crate must survive direct export with delete_unsold enabled.")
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
	var/datum/export_report/container_export_report = export_single_item(container, dry_run = FALSE, delete_unsold = TRUE)
	allocated += container_export_report
	TEST_ASSERT(!QDELETED(container), "A freight shipping container must survive direct export with delete_unsold enabled.")
	qdel(container)

/datum/unit_test/overmap_docking/freight_lifecycle/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	TEST_ASSERT_EQUAL(contract.deadline - world.time, 20 MINUTES, "Ordinary contracts have twenty minutes.")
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
	late_contract.deadline = world.time
	late_contract.expire()
	TEST_ASSERT_EQUAL(late_contract.status, "failed", "An expired contract fails without UI polling.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Donk Co."), 35, "Standing belongs to the issuing corporation.")
	qdel(late)

/// Existing native relocation must preserve an intact crate.
/datum/unit_test/overmap_docking/freight_native_relocation/Run()
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crate.anchored = TRUE
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	TEST_ASSERT(navigation.set_engines_running(TRUE), "Fixture propulsion is required.")
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "Native docking must complete.")
	TEST_ASSERT(overmap_freight_physical_dock(navigation), "Native and chart berth ownership must agree.")
	TEST_ASSERT(contract.check_validity(), "Native relocation must not fail the cargo.")
	var/datum/overmap/sector/space/sector = navigation.sector
	TEST_ASSERT(istype(sector), "The fixture must use a space sector.")
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, get_turf(ship))
	crew.mind_initialize()
	ship.record_away_crew(crew.mind)
	var/obj/machinery/computer/camera_advanced/freight_contract/outpost_console = allocate(__IMPLIED_TYPE__, space.bottom_left_turfs[reservation_decks])
	TEST_ASSERT_EQUAL(outpost_console.get_hull(crew), ship, "An outpost console selects the physically docked assigned hull.")
	outpost_console.session_hull_ref = WEAKREF(ship)
	TEST_ASSERT_EQUAL(outpost_console.get_hull(), ship, "An active outpost session retains its physical hull.")
	TEST_ASSERT(navigation.depart(instant = TRUE), "Native departure must complete.")
	TEST_ASSERT(!outpost_console.get_hull(), "Departure invalidates the pinned outpost session instead of selecting another hull.")
	TEST_ASSERT(!overmap_freight_physical_dock(navigation), "Departed hulls cannot trade at their former berth.")
	TEST_ASSERT(contract.check_validity(), "The crate remains aboard after departure.")
	TEST_ASSERT(contract.complete(FALSE), "The lifecycle transition changes state once without a simulated payout.")
	TEST_ASSERT(!contract.complete(), "A completed contract cannot complete twice.")
	TEST_ASSERT_EQUAL(ship.overmap_ship.freight_reputation_for("Nanotrasen"), 60, "Completion rewards ten standing exactly once.")

/datum/unit_test/overmap_docking/freight_cancelled_relocation
	var/obj/structure/closet/crate/freight_contract/removed_crate
	var/datum/overmap_freight_contract/removed_contract

/datum/unit_test/overmap_docking/freight_cancelled_relocation/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/retained = allocate(__IMPLIED_TYPE__, origin)
	retained.anchored = TRUE
	var/datum/overmap_freight_contract/retained_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, retained)
	removed_crate = allocate(__IMPLIED_TYPE__, get_step(origin, NORTH))
	removed_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, removed_crate)
	ship.preflight_action = CALLBACK(src, PROC_REF(remove_during_preflight))
	TEST_ASSERT(!navigation.dock(instant = TRUE), "The real native approach must cancel.")
	TEST_ASSERT(!navigation.relocating && !navigation.berth_operation, "The cancelled worker must release its navigation state.")
	TEST_ASSERT_EQUAL(retained_contract.status, "active", "A crate still aboard cannot fail merely because a move cancelled.")
	TEST_ASSERT_EQUAL(removed_contract.status, "failed", "The relocation boundary immediately checks the removed crate.")
	TEST_ASSERT_EQUAL(ship.overmap_ship.freight_reputation_for("Nanotrasen"), 35, "Only the removed cargo incurs a penalty.")

/datum/unit_test/overmap_docking/freight_cancelled_relocation/proc/remove_during_preflight()
	TEST_ASSERT(navigation.relocating && navigation.berth_operation, "The native preflight must own the relocation lock.")
	removed_crate.forceMove(space.bottom_left_turfs[reservation_decks])
	TEST_ASSERT_EQUAL(removed_contract.status, "active", "Intermediate relocation membership is not authoritative.")
	navigation.berth_operation.finish()

/// Manual transport must not be eligible for the old camera settlement path.
/datum/unit_test/overmap_docking/freight_manual_transport/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	contract.manual_transport = TRUE
	TEST_ASSERT(contract.check_validity(), "A manually carried shipment is valid aboard the assigned hull.")
	var/mob/living/carbon/human/consistent/operator = allocate(__IMPLIED_TYPE__, origin)
	contract.settling = TRUE
	TEST_ASSERT(!entity.commit_freight_delivery(operator, contract, navigation, origin), "The camera path must never settle a manual shipment.")
	contract.settling = FALSE
	TEST_ASSERT(!contract.reward_paid, "An invalid camera delivery cannot pay.")
	crate.forceMove(space.bottom_left_turfs[reservation_decks])
	TEST_ASSERT_EQUAL(contract.status, "failed", "A manual shipment off the ship in free flight is lost.")

/// Regression: a manual shipment spawned at the source terminal must stay valid before boarding.
/// Destination-only off-hull validity failed such contracts immediately at acceptance.
/datum/unit_test/overmap_docking/freight_manual_source_pickup/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "The fixture ship must dock at the source node.")
	var/datum/overmap/sector/space/sector = navigation.sector
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/turf/counter = space.bottom_left_turfs[reservation_decks]
	var/turf/pickup = get_step(counter, NORTH)
	pickup = pickup.ChangeTurf(/turf/open/floor/plating, pickup.baseturfs, CHANGETURF_NO_AREA_CHANGE)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, pickup)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, entity, sector, "Donk Co.", "Ol Corp", "crate", 500, crate)
	contract.manual_transport = TRUE
	TEST_ASSERT(contract.check_validity(), "A manual shipment awaiting pickup at the source node remains valid ([contract.status]: [contract.failure_reason]).")
	TEST_ASSERT_EQUAL(contract.status, "active", "Source-node pickup must not fail the contract.")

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
	TEST_ASSERT(!QDELETED(crate), "Protected freight survives the native unsold deletion policy.")
	TEST_ASSERT_EQUAL(contract.status, "active", "Export does not fail a protected contract.")
	qdel(crate)
	TEST_ASSERT_EQUAL(contract.status, "failed", "Actual cargo deletion triggers a contract failure.")
	var/obj/structure/shipping_container/freight_contract/heavy = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/heavy_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Donk Co.", "Nanotrasen", "heavy", 1200, heavy)
	heavy.update_integrity(heavy.max_integrity * 0.75)
	TEST_ASSERT_EQUAL(heavy_contract.status, "active", "Minor damage does not destroy a heavy contract.")
	heavy.update_integrity(heavy.max_integrity * 0.5)
	TEST_ASSERT_EQUAL(heavy_contract.status, "failed", "Critical damage fails through the integrity signal.")

/datum/unit_test/overmap_docking/freight_packaging_history/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/failed = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/failed_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, failed)
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(failed, origin), 0, "An active contract crate cannot be quoted.")
	failed.open(force = TRUE, special_effects = FALSE)
	TEST_ASSERT_EQUAL(failed_contract.status, "failed", "Opening a contract crate fails the original contract.")
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(failed, origin), 0, "Failed packaging stays protected.")
	qdel(failed_contract)
	TEST_ASSERT(!failed.freight_contract_ref, "Removing history must clear the old weak reference.")
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(failed, origin), 0, "The restriction does not depend on history.")
	var/obj/structure/closet/crate/freight_contract/completed = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/completed_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Donk Co.", "Nanotrasen", "crate", 500, completed)
	TEST_ASSERT(completed_contract.complete(FALSE), "A terminal completed record must be reachable without simulating a delivery payout.")
	completed.open(force = TRUE, special_effects = FALSE)
	TEST_ASSERT_EQUAL(trade_hub_offered_quantity(completed, origin), 0, "A surviving completed package is not ordinary tare.")
	qdel(completed_contract)
	var/datum/export_report/quote = export_item_and_contents(completed, dry_run = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += quote
	TEST_ASSERT(!length(quote.total_value), "Removing completed history must not unlock ordinary or pirate export.")

/datum/unit_test/overmap_docking/freight_recursive_export/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/outer = allocate(__IMPLIED_TYPE__, origin)
	var/obj/structure/closet/inner = allocate(__IMPLIED_TYPE__, origin)
	inner.forceMove(outer)
	var/mob/living/carbon/human/consistent/passenger = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, passenger)
	passenger.forceMove(inner)
	TEST_ASSERT(contract.check_validity(), "A nested passenger is still physically aboard.")
	var/list/holders = contract.payload_holder_refs
	contract.refresh_payload_holder_signals()
	TEST_ASSERT_EQUAL(contract.payload_holder_refs, holders, "Refreshing the same ancestry must preserve the subscriptions.")
	TEST_ASSERT_EQUAL(length(holders), 2, "Both enclosing containers must be tracked.")
	var/datum/export_report/filtered = export_item_and_contents(outer, ignore_typecache = typecacheof(inner.type, only_root_path = TRUE))
	allocated += filtered
	TEST_ASSERT(!length(filtered.total_value) && !QDELETED(outer) && inner.loc == outer, "Ignoring a nested container for pricing must not hide its passenger.")
	var/datum/export_report/estimate = export_item_and_contents(outer, dry_run = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += estimate
	TEST_ASSERT(!length(estimate.total_value), "Recursive quotes must reject a protected passenger and their containing object.")
	var/datum/export_report/actual = export_item_and_contents(outer, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += actual
	TEST_ASSERT(!length(actual.total_value) && !QDELETED(outer) && !QDELETED(inner) && !QDELETED(passenger), "Recursive sale must neither pay nor delete a passenger through an ancestor.")
	contract.fail("Test terminal state")
	qdel(contract)
	var/list/protection_holders = passenger.freight_passenger_holder_refs
	passenger.refresh_freight_passenger_movement_tracking()
	TEST_ASSERT_EQUAL(passenger.freight_passenger_holder_refs, protection_holders, "An unchanged protected-passenger chain must not churn subscriptions.")
	TEST_ASSERT_EQUAL(length(protection_holders), 4, "The passenger, both holders and original hull must remain subscribed.")
	var/datum/export_report/single = export_single_item(outer, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += single
	TEST_ASSERT(!length(single.total_value) && passenger.loc == inner && inner.loc == outer && !QDELETED(outer), "Single-object export must also protect nested passengers after history removal.")
	var/obj/structure/closet/crate/freight_contract/freight_cargo = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/cargo_contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, freight_cargo)
	cargo_contract.shipment_name = "Nested shipment"
	TEST_ASSERT(cargo_contract.create_freight_manifest(), "A freight crate issues its manifest.")
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/document = cargo_contract.attached_freight_manifest()
	TEST_ASSERT_NOTNULL(document, "The issued freight manifest is attached to the crate.")
	var/obj/structure/closet/crate/outer_cargo = allocate(__IMPLIED_TYPE__, origin)
	var/obj/structure/closet/inner_cargo = allocate(__IMPLIED_TYPE__, origin)
	inner_cargo.forceMove(outer_cargo)
	freight_cargo.forceMove(inner_cargo)
	TEST_ASSERT_EQUAL(cargo_contract.status, "failed", "Nesting material freight fails the active contract.")
	qdel(cargo_contract)
	var/datum/export_report/cargo_actual = export_item_and_contents(outer_cargo, delete_unsold = TRUE, export_markets = list(EXPORT_MARKET_STATION, EXPORT_MARKET_PIRACY))
	allocated += cargo_actual
	TEST_ASSERT(!length(cargo_actual.total_value) && !QDELETED(outer_cargo) && !QDELETED(inner_cargo) && !QDELETED(freight_cargo) && !QDELETED(document), "Recursive sale must neither pay nor delete nested freight cargo and its manifest.")

/datum/unit_test/overmap_docking/freight_manifest_export/Run()
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/contract = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	contract.shipment_name = "Test shipment"
	TEST_ASSERT(contract.create_freight_manifest(), "Issue the waybill.")
	var/obj/item/paper/document = contract.attached_freight_manifest()
	var/datum/export_report/report = export_item_and_contents(crate, delete_unsold = TRUE)
	allocated += report
	TEST_ASSERT(!QDELETED(crate) && !QDELETED(document) && document.loc == crate, "Export preserves the crate and its waybill.")
	document.forceMove(get_turf(crate))
	TEST_ASSERT_EQUAL(contract.freight_manifest_status(), "missing", "A detached waybill is missing at the audit boundary.")
	TEST_ASSERT_EQUAL(contract.stamp_freight_delivery_manifest("missing"), "reattached_original", "An intact waybill on the cargo turf must not produce a duplicate notice.")
	TEST_ASSERT_EQUAL(contract.attached_freight_manifest(), document, "The original is restored and stamped in place.")
	qdel(document)
	TEST_ASSERT_EQUAL(contract.stamp_freight_delivery_manifest("missing"), "duplicate_created", "A genuinely lost waybill needs a new official duplicate.")
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/duplicate = contract.attached_freight_manifest()
	TEST_ASSERT(!QDELETED(duplicate) && duplicate.freight_reissued, "The replacement is explicitly marked as a duplicate.")
	TEST_ASSERT_EQUAL(contract.stamp_freight_delivery_manifest("duplicate"), "duplicate_existing", "An existing duplicate must not be announced as newly issued.")

/// A sender can replace the loot before takeoff, but neither the destination nor passengers can.
/datum/unit_test/overmap_docking/freight_sender_trap/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	entity.freight_reputation["Nanotrasen"] = 0
	var/list/visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	var/list/offer = visible[1]
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "A distrusted carrier can still accept a recovery run.")
	var/list/reservation = entity.freight_reservations[offer["id"]]
	var/token = reservation["token"]
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	TEST_ASSERT(entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, token, crate), "The shipment must commit before sabotage is rolled.")
	entity.release_freight_offer(offer["id"], TRUE, token)
	var/datum/overmap_freight_contract/contract = crate.freight_contract_ref?.resolve()
	TEST_ASSERT_EQUAL(freight_trap_chance(0, 3), 30, "Even the most hostile sender has a 30% cap.")
	TEST_ASSERT_EQUAL(freight_trap_chance(20, 3), 15, "The risk should decrease linearly.")
	TEST_ASSERT_EQUAL(freight_trap_chance(40, 3), 0, "Neutral senders never rig a crate.")
	TEST_ASSERT_EQUAL(freight_trap_chance(0, 2), 6, "The sender trap must respect a crew of two.")
	TEST_ASSERT_EQUAL(freight_trap_chance(20, 1), 3, "A solo pilot gets the same reduction.")
	if(!crate.sender_trap)
		crate.sender_trap = "leak"
	TEST_ASSERT(crate.sender_trap in list("leak", "smoke"), "Only an eligible trap can replace the shipment.")
	TEST_ASSERT(!contract.incident_deadline && contract.incident_roll_pending, "No alarm runs at the berth.")
	entity.freight_reputation["Nanotrasen"] = 50
	TEST_ASSERT(contract.roll_cargo_incident(), "Improving standing cannot reroll an issued shipment.")
	TEST_ASSERT_EQUAL(contract.incident, crate.sender_trap, "The hidden fault replaces the normal event.")
	crate.bust_open()
	TEST_ASSERT_EQUAL(contract.status, "failed", "Breach still fails the contract.")
	TEST_ASSERT(locate(/obj/effect/decal/cleanable/confetti) in origin, "The false bottom must open on a breach.")
	crate.bust_open()
	var/list/sender = overmap_freight_sender("Nanotrasen")
	for(var/item_type in sender["merchandise"])
		TEST_ASSERT(!(locate(item_type) in origin), "A rigged crate must not dispense merchandise.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 35, "Only the first breach costs standing.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Donk Co."), 50, "The destination is unaffected.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_standing, 50, "Passenger reviews are independent.")
	qdel(crate)

/// Exhaust the actual roll space, including both sides of every threshold.
/datum/unit_test/freight_incident_rates/Run()
	for(var/crew_count in 0 to 4)
		for(var/legs in 0 to 3)
			var/list/rates = list("major" = 0, "minor" = 0, "bonus" = 0)
			for(var/roll in 1 to 100)
				var/tier = overmap_freight_incident_tier(roll, legs, crew_count)
				if(tier)
					rates[tier]++
			TEST_ASSERT_EQUAL(rates["major"], crew_count < 3 ? 1 : 5, "Only staffing affects the major share.")
			TEST_ASSERT_EQUAL(rates["bonus"], 5, "The telemetry and surplus share is fixed.")
			var/expected_minor = legs == 0 ? 35 : (legs == 1 ? 45 : 60)
			TEST_ASSERT_EQUAL(rates["minor"], crew_count < 3 ? 7 : expected_minor, "Incorrect quiet-leg adjustment for [crew_count] crew after [legs] legs.")
	var/list/crates = freight_incident_pool("major", TRUE, FALSE)
	var/list/heavy = freight_incident_pool("major", FALSE, FALSE)
	for(var/id in list("fugitive", "stowaway", "cryo", "monkeys", "spiders", "organism", "cache"))
		TEST_ASSERT(crates[id] && !heavy[id], "A crate occupant or cache must never spawn from a heavy container.")

/datum/unit_test/overmap_docking/freight_alarm_limits/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/first = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	entity.freight_departed("Nanotrasen")
	entity.freight_arrived("Nanotrasen")
	TEST_ASSERT_EQUAL(entity.freight_quiet_legs, 0, "Returning to the same berth must not charge the quiet-leg bonus.")
	entity.freight_departed("Nanotrasen")
	TEST_ASSERT_EQUAL(entity.freight_leg_crew, 0, "The unmanned fixture has no online crew.")
	entity.freight_arrived("Donk Co.")
	TEST_ASSERT_EQUAL(entity.freight_quiet_legs, 0, "Short-handed legs do not build up the guarantee.")
	for(var/index in 1 to 3)
		entity.freight_departed("Nanotrasen")
		entity.freight_leg_crew = 3
		entity.freight_arrived("Donk Co.")
		entity.freight_arrived("Donk Co.")
	TEST_ASSERT_EQUAL(entity.freight_quiet_legs, 3, "Each completed crossing counts once.")
	entity.freight_departed("Donk Co.")
	entity.freight_leg_crew = 2
	first.process_incident()
	TEST_ASSERT(!first.incident_deadline, "A previously earned guarantee cannot force an alarm on two crew.")
	entity.freight_arrived("Nanotrasen")
	entity.freight_departed("Nanotrasen")
	entity.freight_leg_crew = 3
	first.process_incident()
	TEST_ASSERT(first.incident_deadline, "A quiet streak must trigger on the next flight even on carried cargo.")
	TEST_ASSERT_EQUAL(entity.freight_quiet_legs, 0, "An actual alarm resets the streak.")
	TEST_ASSERT(!entity.freight_alarm_available(), "Alarms cannot start back to back.")
	entity.freight_next_alarm = 0
	var/obj/structure/closet/crate/freight_contract/other = allocate(__IMPLIED_TYPE__, get_step(ship, NORTH))
	var/datum/overmap_freight_contract/second = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, other)
	second.incident = "fire"
	second.process_incident()
	TEST_ASSERT(second.incident_deadline && second.packing_fire, "A second alarm can start when spacing permits.")
	entity.freight_next_alarm = 0
	TEST_ASSERT(!entity.freight_alarm_available(), "Two unresolved alarms must block a third.")
	other.extinguish()
	second.process_incident()
	TEST_ASSERT(!second.incident_deadline && !second.packing_fire && entity.freight_alarm_available(), "An extinguisher clears the alarm and frees a slot.")
	TEST_ASSERT_EQUAL(second.reward, 500, "Extinguished cargo keeps its tariff.")
	entity.freight_arrived("Donk Co.")
	TEST_ASSERT_EQUAL(entity.freight_quiet_legs, 0, "A flight with resolved incidents is not quiet.")

/datum/unit_test/overmap_docking/freight_cache_settlement/Run()
	var/turf/origin = get_turf(ship)
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	var/datum/overmap_freight_contract/trip = allocate(__IMPLIED_TYPE__, ship.overmap_ship, navigation.sector, "Nanotrasen", "Donk Co.", "crate", 500, crate)
	trip.incident = "cache"
	trip.process_incident()
	TEST_ASSERT(trip.incident_deadline, "A customs choice must keep the cargo pending.")
	trip.resolve_incident(TRUE)
	trip.resolve_incident(TRUE)
	TEST_ASSERT_EQUAL(trip.reward, 600, "Declaring contraband grants exactly one premium.")
	TEST_ASSERT(!trip.incident_deadline && !crate.seal_broken, "Inspecting the exterior pocket preserves the seal.")


/datum/unit_test/freight_trade_pad_display/Run()
	var/turf/tile = run_loc_floor_bottom_left
	var/obj/machinery/trade_hub_core/core = allocate(__IMPLIED_TYPE__, tile)
	var/obj/machinery/trade_hub_pad/input/pad = allocate(__IMPLIED_TYPE__, tile)
	var/obj/item/bounty_cube/cube = allocate(__IMPLIED_TYPE__, tile)
	var/obj/item/bounty_cube/zero_cube = allocate(__IMPLIED_TYPE__, tile)
	var/obj/item/paper/unrelated = allocate(__IMPLIED_TYPE__, tile)
	cube.bounty_value = 100
	cube.speed_bonus = 0
	zero_cube.bounty_value = 0
	zero_cube.speed_bonus = 0
	var/list/snapshot = core.trade_pad_snapshot(pad)
	var/list/protected_cache = snapshot["protected"]
	var/list/base_prices = snapshot["reward_base_prices"]
	var/list/first = core.get_reward_buyback(tile, "bounty_cube", 100, protected_cache, base_prices)
	TEST_ASSERT_EQUAL(first[cube], 100, "Positive reward is appraised once per snapshot.")
	TEST_ASSERT(zero_cube in base_prices, "Zero reward base must be memoized.")
	TEST_ASSERT(!(unrelated in protected_cache), "Unrelated type does not need recursive protection checks.")
	cube.bounty_value = 200
	zero_cube.bounty_value = 300
	var/list/second = core.get_reward_buyback(tile, "bounty_cube", 150, protected_cache, base_prices)
	TEST_ASSERT_EQUAL(second[cube], 150, "Viewer rate multiplies the same cached base.")
	TEST_ASSERT(!(zero_cube in second), "Zero remains memoized in this display generation.")
	var/list/fresh = core.get_reward_buyback(tile, "bounty_cube", 100)
	TEST_ASSERT_EQUAL(fresh[cube], 200, "Fresh sale appraisal cannot use the preview cache.")
	TEST_ASSERT_EQUAL(fresh[zero_cube], 300, "Fresh sale appraises previously zero base.")
	var/idle_timer = core.trade_pad_snapshot_idle_timer
	core.trade_pad_snapshot_until = world.time
	var/list/rebuilt = core.trade_pad_snapshot(pad)
	TEST_ASSERT(rebuilt != snapshot && !length(rebuilt["reward_base_prices"]), "TTL rebuild creates a new appraisal generation.")
	TEST_ASSERT_EQUAL(core.trade_pad_snapshot_idle_timer, idle_timer, "Quiet refresh retains the one idle timer.")
	cube.forceMove(get_step(tile, EAST))
	TEST_ASSERT_NULL(core.trade_pad_snapshot, "Leaving the input dirties display immediately.")
	core.trade_pad_snapshot(pad)
	TEST_ASSERT(!(WEAKREF(cube) in core.trade_pad_snapshot_watchers), "Detached items are removed from tracked set on rebuild.")
	qdel(pad)
	TEST_ASSERT(!length(core.trade_pad_snapshot_watchers) && !core.trade_pad_snapshot_idle_timer, "Deleted pad tears down watchers and idle timer.")
