/datum/unit_test/overmap_docking/freight_accept_and_payout/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	var/list/board = seed_freight_slots("crate", 1)
	var/list/visible = entity.visible_freight_offers("Nanotrasen", list("Donk Co."))
	var/list/offer = visible[1]
	TEST_ASSERT_EQUAL(offer["kind"], "crate", "The seeded cargo offer must be available.")
	TEST_ASSERT(entity.reserve_freight_offer("Nanotrasen", offer, origin), "The production reservation must succeed.")
	var/list/reservation = entity.freight_reservations[offer["id"]]
	var/token = reservation["token"]
	var/expected_reward = offer["reward"]
	var/expected_express = !!offer["express"]
	var/obj/structure/closet/crate/freight_contract/crate = allocate(__IMPLIED_TYPE__, origin)
	crate.anchored = TRUE
	TEST_ASSERT(entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, token, crate), "The real acceptance transaction must register an ordinary cargo contract.")
	entity.release_freight_offer(offer["id"], TRUE, token)
	var/datum/overmap_freight_contract/contract = crate.freight_contract_ref?.resolve()
	TEST_ASSERT_NOTNULL(contract, "Acceptance must register its exact payload.")
	TEST_ASSERT(!crate.sender_trap, "A neutral sender must never substitute the cargo.")
	var/obj/item/paper/fluff/jobs/cargo/manifest/freight/manifest = crate.manifest?.resolve()
	TEST_ASSERT_NOTNULL(manifest, "Accepted cargo crates receive an attached transport invoice.")
	TEST_ASSERT_EQUAL(manifest.order_id, contract.freight_waybill_number, "The invoice must carry the issued waybill number.")
	TEST_ASSERT_EQUAL(manifest.order_cost, 0, "Freight invoices must not carry a refundable supply order value.")
	TEST_ASSERT(contract.freight_manifest_matches(manifest), "The issued paper must pass the receiving terminal check.")
	TEST_ASSERT_EQUAL(manifest.loc, crate, "The invoice is attached inside the crate and exposed by its manifest overlay.")
	TEST_ASSERT(!overmap_freight_payload_has_unexpected_contents(crate), "The attached invoice is not treated as unauthorized cargo.")
	contract.incident = null
	contract.incident_deadline = null
	TEST_ASSERT_EQUAL(contract.express, expected_express, "The server-generated urgency survives acceptance.")
	TEST_ASSERT_EQUAL(contract.reward, expected_reward, "The quoted reward survives acceptance.")
	TEST_ASSERT_EQUAL(contract.deadline - world.time, expected_express ? (10 MINUTES) : (20 MINUTES), "The generated modifier determines the deadline.")
	TEST_ASSERT(!contract.accepting && contract.deadline_timer && contract.audit_timer, "A committed contract owns the real lifecycle timers.")
	TEST_ASSERT_EQUAL(board["used"], 1, "Acceptance consumes one offer.")
	TEST_ASSERT(!entity.commit_freight_payload(navigation.sector, "Nanotrasen", offer, origin, token, crate), "The consumed offer cannot create another contract.")
	TEST_ASSERT_EQUAL(entity.active_freight_contract_count(), 1, "Only one active contract may exist.")
	TEST_ASSERT(navigation.set_engines_running(TRUE), "The fixture needs propulsion.")
	TEST_ASSERT(navigation.dock(instant = TRUE, station_authorized = TRUE), "The real ship must dock before settlement.")
	var/datum/overmap/sector/space/sector = navigation.sector
	TEST_ASSERT(istype(sector), "The fixture must use a space sector.")
	sector.trade_outpost_names = list("[bay.z]" = "Donk Co.")
	var/turf/counter = space.bottom_left_turfs[reservation_decks]
	var/obj/machinery/trade_hub_core/core = allocate(__IMPLIED_TYPE__, counter)
	core.hub_id = "freight_payout_[REF(src)]"
	var/obj/machinery/computer/trade_hub/terminal = allocate(__IMPLIED_TYPE__, get_step(counter, EAST))
	terminal.hub_id = core.hub_id
	core.power_change()
	terminal.power_change()
	core.set_is_operational(TRUE)
	terminal.set_is_operational(TRUE)
	var/obj/machinery/computer/camera_advanced/freight_contract/console = allocate(__IMPLIED_TYPE__, get_step(counter, NORTH))
	var/mob/living/carbon/human/consistent/operator = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/turf/payment_tile = get_turf(console)
	TEST_ASSERT_EQUAL(entity.freight_current_outpost(), "Donk Co.", "The shared ship service resolves the physical receiving terminal without a console.")
	TEST_ASSERT_EQUAL(overmap_freight_core_at_level(counter.z), core, "The unique core warms the cache.")
	TEST_ASSERT_EQUAL(overmap_freight_terminal_at_level(counter.z), terminal, "The unique terminal warms the cache.")
	var/obj/machinery/trade_hub_core/duplicate_core = allocate(__IMPLIED_TYPE__, counter)
	duplicate_core.hub_id = "[core.hub_id]_duplicate"
	TEST_ASSERT(!overmap_freight_core_at_level(counter.z, TRUE), "A fresh core lookup rejects a duplicate even after warming its cache.")
	TEST_ASSERT(!entity.freight_current_outpost(TRUE), "A duplicate core makes the node unavailable to critical operations.")
	qdel(duplicate_core)
	TEST_ASSERT_EQUAL(overmap_freight_core_at_level(counter.z, TRUE), core, "Removing the duplicate restores the unique core.")
	var/obj/machinery/computer/trade_hub/duplicate_terminal = allocate(__IMPLIED_TYPE__, get_step(counter, EAST))
	duplicate_terminal.hub_id = core.hub_id
	TEST_ASSERT(!overmap_freight_terminal_at_level(counter.z, TRUE), "A fresh terminal lookup rejects a duplicate even after warming its cache.")
	TEST_ASSERT(!entity.freight_current_outpost(TRUE), "A duplicate terminal makes the node unavailable to critical operations.")
	qdel(duplicate_terminal)
	TEST_ASSERT_EQUAL(entity.freight_current_outpost(TRUE), "Donk Co.", "Removing the duplicate restores the trade node.")
	contract.settling = TRUE
	TEST_ASSERT_EQUAL(console.current_outpost(navigation), "Donk Co.", "The console delegates to the shared service.")
	TEST_ASSERT(entity.commit_freight_delivery(operator, contract, navigation, get_turf(crate)), "The ship-owned settlement used by both interfaces must deliver the registered payload.")
	TEST_ASSERT(QDELETED(crate), "Delivery consumes the delivered crate.")
	TEST_ASSERT(!QDELETED(manifest) && isturf(manifest.loc), "The stamped waybill stays behind as paper.")
	TEST_ASSERT_EQUAL(contract.status, "completed", "The delivered crate must have a closed contract.")
	var/datum/bank_account/remote/freight_account = entity.get_freight_account()
	TEST_ASSERT_NOTNULL(freight_account, "The ship owns a dedicated freight account.")
	TEST_ASSERT(!freight_account.add_to_accounts, "The ship account is not registered as a personal or station account.")
	TEST_ASSERT(isnull(freight_account.account_id) && isnull(freight_account.pay_token), "The ship account has no public account ID or payment token.")
	TEST_ASSERT_EQUAL(freight_account.account_balance, expected_reward, "The delivered reward is credited to the ship account.")
	TEST_ASSERT_EQUAL(length(entity.freight_finance_history), 1, "The ship ledger records one delivery.")
	var/list/transaction = entity.freight_finance_history[1]
	TEST_ASSERT_EQUAL(transaction["amount"], expected_reward, "The ledger records the contract reward.")
	TEST_ASSERT_EQUAL(transaction["balance"], expected_reward, "The ledger records the resulting balance.")
	TEST_ASSERT(contract.reward_paid, "Payment is marked on the contract independently of the retained ledger.")
	TEST_ASSERT(!entity.pay_freight_contract(contract), "A repeated payment request cannot credit the same contract twice.")
	var/obj/item/holochip/payment = locate(/obj/item/holochip) in payment_tile
	TEST_ASSERT(!payment, "Ship-account settlement does not create physical cash.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 60, "Delivery raises the issuing standing exactly once.")
	var/obj/structure/closet/crate/freight_contract/outage_crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/outage_contract = allocate(__IMPLIED_TYPE__, entity, sector, "Nanotrasen", "Donk Co.", "crate", 500, outage_crate)
	terminal.panel_open = TRUE
	TEST_ASSERT(entity.freight_destination_outage(outage_contract), "The docked destination remains identifiable when its terminal is unavailable.")
	TEST_ASSERT(outage_contract.resolve_freight_deadline(), "An intact delivery at an offline destination may close.")
	TEST_ASSERT_EQUAL(outage_contract.status, "failed", "An unavailable destination cannot be paid as a completed delivery.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 60, "An outage at the actual destination does not penalize the carrier.")
	TEST_ASSERT(!outage_contract.reward_paid, "An unavailable destination never grants a fare.")
	terminal.panel_open = FALSE
	TEST_ASSERT(!entity.commit_freight_delivery(operator, contract, navigation, payment_tile), "A repeated settlement cannot pay again.")
	TEST_ASSERT_EQUAL(freight_account.account_balance, expected_reward, "Repeated settlement cannot change the ship balance.")
	TEST_ASSERT_EQUAL(length(entity.freight_finance_history), 1, "Repeated settlement cannot duplicate the ledger entry.")
	TEST_ASSERT_EQUAL(entity.freight_reputation_for("Nanotrasen"), 60, "Repeated settlement cannot change standing.")
	// Exercise the real bank adjustment and the optional, operation-local receipt.
	freight_account.account_balance = 0
	freight_account.account_debt = 300
	var/obj/structure/closet/crate/freight_contract/debt_crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/debt_contract = allocate(__IMPLIED_TYPE__, entity, sector, "Nanotrasen", "Donk Co.", "crate", 800, debt_crate)
	debt_contract.settling = TRUE
	var/list/payment_receipt = list()
	TEST_ASSERT(entity.pay_freight_contract(debt_contract, payment_receipt = payment_receipt), "The payment should settle an outstanding ship debt.")
	TEST_ASSERT_EQUAL(payment_receipt["gross"], 800, "Receipt retains the gross fare.")
	TEST_ASSERT_EQUAL(payment_receipt["posted_amount"], 500, "Only the net amount is available to spend.")
	TEST_ASSERT_EQUAL(payment_receipt["debt_collected"], 300, "The receipt reports the actual debt collection.")
	var/list/debt_entry = entity.freight_finance_history[1]
	TEST_ASSERT_EQUAL(debt_entry["posted_amount"], payment_receipt["posted_amount"], "The receipt and ledger use the same balance delta.")
	TEST_ASSERT_EQUAL(debt_entry["debt_collected"], payment_receipt["debt_collected"], "The receipt and ledger use the same debt delta.")
	TEST_ASSERT_EQUAL(entity.freight_payment_notice("Тариф 800", payment_receipt, null), "Тариф 800", "A recipient without finance permission gets only the public text.")
	operator.mind_initialize()
	ship.record_away_crew(operator.mind)
	TEST_ASSERT(entity.freight_has_permission(operator.mind, "FINANCE_VIEW"), "Registered crew have default financial access.")
	TEST_ASSERT(entity.freight_payment_notice("Тариф 800", payment_receipt, operator.mind) != "Тариф 800", "A finance viewer receives the actual operation details.")
	var/list/repeated_receipt = list()
	TEST_ASSERT(!entity.pay_freight_contract(debt_contract, payment_receipt = repeated_receipt) && !length(repeated_receipt), "Repeating a payment creates no second receipt or payment.")
	freight_account.account_balance = 0
	freight_account.account_debt = 1200
	var/obj/structure/closet/crate/freight_contract/full_debt_crate = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/full_debt_contract = allocate(__IMPLIED_TYPE__, entity, sector, "Nanotrasen", "Donk Co.", "crate", 800, full_debt_crate)
	full_debt_contract.settling = TRUE
	var/list/full_debt_receipt = list()
	TEST_ASSERT(entity.pay_freight_contract(full_debt_contract, payment_receipt = full_debt_receipt), "A gross payment still succeeds if fully collected for debt.")
	TEST_ASSERT_EQUAL(full_debt_receipt["posted_amount"], 0, "A fully collected payment adds nothing to the balance.")
	TEST_ASSERT_EQUAL(full_debt_receipt["debt_collected"], 800, "Debt collection is capped by the paid amount.")

/// Free exchange notices expire unless extended, while archive entries retain their final status.
/datum/unit_test/freight_delivery_order_lifecycle/Run()
	var/datum/delivery_board/board = allocate(__IMPLIED_TYPE__)
	var/mob/living/carbon/human/consistent/author = allocate(/mob/living/carbon/human/consistent, run_loc_floor_bottom_left)
	author.mind_initialize()
	var/datum/record/crew/member = allocate(__IMPLIED_TYPE__)
	member.name = author.real_name
	TEST_ASSERT_NULL(board.post(author, member, list("details" = "Доставить два ящика", "meeting" = "У бара", "price" = 100)), "A valid delivery notice is posted.")
	var/datum/delivery_order/order = board.orders["1"]
	TEST_ASSERT_NOTNULL(order, "Posting adds the notice to the board.")
	TEST_ASSERT_EQUAL(order.expires_at - world.time, 30 MINUTES, "A free notice gets the full lifetime.")
	var/list/live_row = order.row(author.mind, null, FALSE)
	TEST_ASSERT(live_row["expiresIn"] > 0, "A free notice exposes its remaining lifetime.")
	TEST_ASSERT("extend" in order.options(author.mind, null), "The author can extend a free notice.")
	order.expires_at = world.time + (1 SECONDS)
	var/revision = order.revision
	TEST_ASSERT_NULL(board.change(author, null, "extend", list("id" = order.id, "revision" = revision)), "Extending a live free notice succeeds.")
	TEST_ASSERT_EQUAL(order.revision, revision + 1, "Extension advances the optimistic revision.")
	TEST_ASSERT(order.expires_at >= world.time + (30 MINUTES), "Extension resets the notice lifetime.")
	order.expires_at = world.time
	TEST_ASSERT(board.prune_orders(), "An expired free notice is pruned.")
	TEST_ASSERT_NULL(board.orders[order.id], "The expired notice leaves the active board.")
	TEST_ASSERT(order in board.archive, "The expired notice is archived ([length(board.archive)] entries).")
	TEST_ASSERT_EQUAL(order.status, "Истёк", "The expired notice keeps the expired status, got [order.status].")
	TEST_ASSERT_EQUAL(order.row(author.mind, null, TRUE)["status"], "Истёк", "The archive keeps the stored final status instead of presenting the notice as free.")

/datum/unit_test/overmap_docking/ship_bank/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	TEST_ASSERT_NULL(entity.get_freight_account(), "Unconfigured hulls have no private account.")
	ship.ship_bank = TRUE
	var/mob/living/carbon/human/consistent/captain = allocate(__IMPLIED_TYPE__, get_turf(ship))
	captain.mind_initialize()
	var/datum/job/role = SSjob.get_job_type(/datum/job/away_mission/nt_patrol_commander)
	captain.mind.set_assigned_role(role)
	ship.record_away_crew(captain.mind)
	var/obj/item/modular_computer/pda/crew/generic_device = allocate(__IMPLIED_TYPE__, get_turf(ship))
	TEST_ASSERT_NULL(generic_device.find_file_by_name("ship_bank"), "Station PDA presets must not include banking.")
	var/obj/item/modular_computer/pda/crew/patrol/device = allocate(__IMPLIED_TYPE__, get_turf(ship))
	TEST_ASSERT_NULL(device.find_file_by_name("ship_bank"), "Patrol PDAs receive banking only on assignment.")
	TEST_ASSERT_NULL(device.find_file_by_name("freight_manager"), "Patrol PDAs must not be freight carrier presets.")
	captain.equip_to_slot_or_del(allocate(/obj/item/clothing/under/color/grey), ITEM_SLOT_ICLOTHING)
	TEST_ASSERT(captain.equip_to_slot_if_possible(device, ITEM_SLOT_LPOCKET), "The patrol PDA must be equipped before job setup.")
	role.after_spawn(captain, null)
	var/datum/computer_file/program/ship_bank/bank = device.find_file_by_name("ship_bank")
	TEST_ASSERT_NOTNULL(bank, "The patrol commander receives banking without a freight licence.")
	TEST_ASSERT_EQUAL(bank.bank_ship(captain), entity, "The assigned commander can use the onboard bank.")
	var/datum/bank_account/personal = entity.freight_personal_account_for(captain)
	allocated += personal
	personal.account_balance = 500
	TEST_ASSERT(entity.deposit_ship_funds(captain, 300), "The commander can fund the patrol ship.")
	TEST_ASSERT(!entity.deposit_ship_funds(captain, 300), "Overdrafts must fail.")
	TEST_ASSERT_EQUAL(personal.account_balance, 200, "Only the successful deposit debits the commander.")
	var/mob/living/carbon/human/consistent/member = allocate(__IMPLIED_TYPE__, get_turf(ship))
	member.mind_initialize()
	device.forceMove(member)
	TEST_ASSERT_NULL(bank.bank_ship(member), "Possession of a crew PDA does not grant station staff access.")
	ship.record_away_crew(member.mind)
	TEST_ASSERT_NOTNULL(entity.freight_finance_data(member.mind), "Registered crew can read the ledger by default.")
	var/list/payroll = entity.freight_access_data(member.mind, bank = TRUE)
	TEST_ASSERT(payroll && !payroll["canManageAccess"] && !payroll["members"][1]["permissions"], "Payroll does not expose permission controls or grants.")
	TEST_ASSERT(entity.configure_freight_payroll(member.mind, null, 250), "Crew can configure payroll by default.")
	TEST_ASSERT(!entity.set_ship_permissions(member.mind, REF(captain.mind), list(), TRUE), "Only the commander can change bank rights.")
	TEST_ASSERT(entity.set_ship_permissions(captain.mind, REF(member.mind), list(), TRUE), "The captain may revoke all banking rights.")
	TEST_ASSERT_NULL(entity.freight_finance_data(member.mind), "Revocation hides the ledger.")
	var/list/private_receipt = list()
	entity.write_freight_payment_receipt(private_receipt, 800, 500, 300)
	TEST_ASSERT_EQUAL(entity.freight_payment_notice("Тариф 800", private_receipt, member.mind), "Тариф 800", "Revocation also hides details in the payment notice.")
	TEST_ASSERT(!entity.pay_freight_bonus(member.mind, REF(captain.mind), 100), "Revocation blocks payouts.")
	TEST_ASSERT(!entity.set_ship_permissions(captain.mind, REF(member.mind), list("PAYROLL"), TRUE), "Payroll requires ledger access.")
	TEST_ASSERT(!entity.set_ship_permissions(captain.mind, REF(member.mind), list("FINANCE_VIEW"), FALSE), "Logistics cannot grant financial rights.")
	TEST_ASSERT(entity.set_ship_permissions(captain.mind, REF(member.mind), list("FINANCE_VIEW"), TRUE), "The commander can delegate bank viewing.")
	TEST_ASSERT(entity.set_ship_permissions(captain.mind, REF(member.mind), list(), FALSE), "Logistics can be revoked separately.")
	TEST_ASSERT(!entity.freight_has_permission(member.mind, "VIEW") && entity.freight_finance_data(member.mind), "Revoking logistics preserves financial access.")
	TEST_ASSERT(!entity.configure_freight_payroll(member.mind, null, 100), "A viewer cannot edit payroll.")
	TEST_ASSERT(entity.configure_freight_payroll(captain.mind, null, 100), "Patrol can set a salary fund.")
	TEST_ASSERT(entity.configure_freight_payroll(captain.mind, REF(captain.mind), 50), "Assign a share.")
	entity.issue_freight_payroll()
	TEST_ASSERT(entity.pay_freight_bonus(captain.mind, REF(captain.mind), 100), "Patrol can pay bonuses.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, 150, "Salary and bonus debit the funded ship.")
	TEST_ASSERT_EQUAL(personal.account_balance, 350, "Crew pay reaches the personal account.")
	var/balance_before_dead_bonus = entity.get_freight_account().account_balance
	member.death()
	TEST_ASSERT(!entity.pay_freight_bonus(captain.mind, REF(member.mind), 100), "A dead crew member cannot receive a ship bonus.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, balance_before_dead_bonus, "A rejected bonus does not debit the ship.")
	TEST_ASSERT(!entity.freight_board("Nanotrasen"), "Bank access does not enable freight.")

/// Paying a bonus must resolve the recipient's account independently of any borrowed card.
/datum/unit_test/overmap_docking/freight_bonus/Run()
	ship.ship_bank = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_turf(ship)
	var/mob/living/carbon/human/consistent/crew = allocate(__IMPLIED_TYPE__, origin)
	crew.mind_initialize()
	ship.record_away_crew(crew.mind)
	crew.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/nt_patrol_commander))
	var/datum/bank_account/remote/ship_account = entity.get_freight_account()
	TEST_ASSERT_NOTNULL(ship_account, "The ship account was not created for its first financial read.")
	ship_account.account_balance = 1234
	var/obj/item/card/id/advanced/captain_id = allocate(__IMPLIED_TYPE__, origin)
	crew.equip_to_slot_or_del(allocate(/obj/item/clothing/under/color/grey), ITEM_SLOT_ICLOTHING)
	TEST_ASSERT(crew.equip_to_slot_if_possible(captain_id, ITEM_SLOT_ID), "The test captain needs an ID card for personal banking.")
	TEST_ASSERT(!crew.account_id, "The test captain starts without a paycheck-created personal account.")
	TEST_ASSERT(entity.pay_freight_bonus(crew.mind, REF(crew.mind), 100), "The captain can issue a bonus to their own newly linked account.")
	var/datum/bank_account/personal_account = SSeconomy.bank_accounts_by_id["[crew.account_id]"]
	TEST_ASSERT_NOTNULL(personal_account, "Self-payment creates a registered personal bank account.")
	allocated += personal_account
	TEST_ASSERT_EQUAL(captain_id.registered_account, personal_account, "The new personal account is linked to the captain's ID card.")
	TEST_ASSERT_EQUAL(personal_account.account_balance, 100, "The captain receives the bonus into their own account.")
	TEST_ASSERT_EQUAL(ship_account.account_balance, 1134, "The ship account is debited exactly once.")
	var/mob/living/carbon/human/consistent/no_id_captain = allocate(__IMPLIED_TYPE__, origin)
	no_id_captain.mind_initialize()
	no_id_captain.mind.set_assigned_role(SSjob.get_job_type(/datum/job/away_mission/nt_patrol_commander))
	ship.record_away_crew(no_id_captain.mind)
	TEST_ASSERT(!no_id_captain.account_id && !no_id_captain.wear_id, "The second captain starts without a personal account or equipped ID.")
	var/saved_balance = ship_account.account_balance
	ship_account.account_balance = 0
	TEST_ASSERT(!entity.pay_freight_bonus(no_id_captain.mind, REF(no_id_captain.mind), 100), "An unfunded bonus must fail.")
	TEST_ASSERT(!no_id_captain.account_id, "A rejected bonus must not register a personal account.")
	ship_account.account_balance = saved_balance
	TEST_ASSERT(entity.pay_freight_bonus(no_id_captain.mind, REF(no_id_captain.mind), 100), "A captain without an equipped ID can still pay a bonus to themselves.")
	var/datum/bank_account/no_id_personal = SSeconomy.bank_accounts_by_id["[no_id_captain.account_id]"]
	TEST_ASSERT_NOTNULL(no_id_personal, "Self-payment without an ID creates a registered personal account.")
	allocated += no_id_personal
	TEST_ASSERT_EQUAL(no_id_personal.account_balance, 100, "The no-ID captain receives the bonus into their personal account.")
	TEST_ASSERT_EQUAL(ship_account.account_balance, 1034, "The no-ID self-payment debits the ship account exactly once.")
	var/mob/living/carbon/human/consistent/foreign_card_recipient = allocate(__IMPLIED_TYPE__, origin)
	foreign_card_recipient.mind_initialize()
	var/obj/item/card/id/advanced/foreign_card = allocate(__IMPLIED_TYPE__, origin)
	foreign_card.set_account(personal_account)
	foreign_card_recipient.equip_to_slot_or_del(allocate(/obj/item/clothing/under/color/grey), ITEM_SLOT_ICLOTHING)
	TEST_ASSERT(foreign_card_recipient.equip_to_slot_if_possible(foreign_card, ITEM_SLOT_ID), "The recipient wears another crew member's card.")
	TEST_ASSERT(!foreign_card_recipient.account_id, "The recipient has no established account.")
	var/datum/bank_account/own_account = entity.freight_personal_account_for(foreign_card_recipient)
	TEST_ASSERT_NOTNULL(own_account, "A recipient with a foreign ID receives a separate account.")
	allocated += own_account
	TEST_ASSERT(own_account != personal_account, "A foreign card cannot replace the recipient's banking identity.")
	TEST_ASSERT_EQUAL(foreign_card.registered_account, personal_account, "The foreign card must remain linked to its original account.")
	TEST_ASSERT_EQUAL(personal_account.account_balance, 100, "No funds may be moved from the foreign account.")
	TEST_ASSERT_EQUAL(entity.freight_personal_account_for(foreign_card_recipient), own_account, "Later bonuses resolve the same personal account.")

/datum/unit_test/overmap_docking/freight_neutral_route/Run()
	var/datum/overmap/ship/entity = ship.overmap_ship
	ship.freight_carrier = TRUE
	var/mob/living/carbon/human/consistent/first = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/mob/living/carbon/human/consistent/second = allocate(__IMPLIED_TYPE__, get_turf(ship))
	var/datum/overmap_freight_contract/lead = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 500, first)
	var/datum/overmap_freight_contract/next_trip = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 500, second)
	var/opening = entity.get_freight_account().account_balance
	lead.settling = TRUE
	next_trip.settling = TRUE
	TEST_ASSERT(entity.settle_unrated_passenger(lead, first), "Neutral handoff settles.")
	TEST_ASSERT(QDELETED(first) && lead.trip_rating_locked, "An unrated handoff removes the passenger and closes feedback.")
	TEST_ASSERT(next_trip.route_bonus_pending, "Neutral handoff unlocks the companion fare.")
	TEST_ASSERT(entity.settle_unrated_passenger(next_trip, second), "The companion also disembarks without a rating.")
	TEST_ASSERT(!entity.settle_unrated_passenger(next_trip, second), "No double payment.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, opening + 1050, "Exactly one route bonus.")
	TEST_ASSERT_EQUAL(entity.freight_passenger_neutralized, 2, "Both journeys counted exactly once.")

/// Companion fares and detention bonuses must compose in either settlement order.
/datum/unit_test/overmap_docking/freight_detention_route_bonus/Run()
	ship.freight_carrier = TRUE
	var/datum/overmap/ship/entity = ship.overmap_ship
	var/turf/origin = get_step(ship, NORTH)
	var/mob/living/carbon/human/consistent/first = allocate(/mob/living/carbon/human/consistent, origin)
	var/mob/living/carbon/human/consistent/second = allocate(/mob/living/carbon/human/consistent, origin)
	var/datum/overmap_freight_contract/lead = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 500, first)
	var/datum/overmap_freight_contract/detained = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, second)
	detained.hostile_passenger = TRUE
	var/opening_balance = entity.get_freight_account().account_balance
	lead.settling = TRUE
	TEST_ASSERT(entity.settle_unrated_passenger(lead, first), "The first companion journey settles.")
	TEST_ASSERT(detained.route_bonus_pending, "Delivering cargo first grants the later detention fare its companion bonus.")
	detained.settling = TRUE
	TEST_ASSERT(detained.neutralize_hostile("Detained", 0.5), "The detained passenger still receives the arrest payout.")
	TEST_ASSERT_EQUAL(detained.route_bonus, 50, "The companion supplement is recorded on the detention trip.")
	TEST_ASSERT_EQUAL(detained.reward, 850, "The ordinary detention payout includes the companion supplement.")
	TEST_ASSERT_EQUAL(detained.detention_bonus_amount, 400, "The arrest bonus stays half of the base fare, separate from the companion supplement.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, opening_balance + 1750, "The pairing pays the fare, route supplement and detention bonus once.")
	var/after_first_pair = entity.get_freight_account().account_balance
	var/mob/living/carbon/human/consistent/third = allocate(/mob/living/carbon/human/consistent, origin)
	var/mob/living/carbon/human/consistent/fourth = allocate(/mob/living/carbon/human/consistent, origin)
	var/datum/overmap_freight_contract/next_normal = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 500, third)
	var/datum/overmap_freight_contract/next_hostile = allocate(__IMPLIED_TYPE__, entity, navigation.sector, "Nanotrasen", "Donk Co.", "passenger", 800, fourth)
	next_hostile.hostile_passenger = TRUE
	next_hostile.settling = TRUE
	TEST_ASSERT(next_hostile.neutralize_hostile("Detained first", 0.5), "The arrested passenger can settle before the companion trip.")
	TEST_ASSERT(next_normal.route_bonus_pending, "A detention payout unlocks the next active trip to the same node.")
	next_normal.settling = TRUE
	TEST_ASSERT(entity.settle_unrated_passenger(next_normal, third), "The following companion trip settles.")
	TEST_ASSERT_EQUAL(next_normal.route_bonus, 50, "Settling the detention trip first still pays the following companion bonus.")
	TEST_ASSERT_EQUAL(next_normal.reward, 550, "The companion payout retains the supplement on the next trip.")
	TEST_ASSERT_EQUAL(entity.get_freight_account().account_balance, after_first_pair + 1750, "Both settlement orders yield the same total payout.")
