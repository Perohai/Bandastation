/datum/overmap_freight_contract
	/// Start of the current uninterrupted settling or ventilation period.
	var/stable_since
	var/label_code
	var/datum/weakref/first_operator

/datum/overmap_freight_contract/proc/cargo_problem_description()
	switch(incident)
		if("vents")
			return "Перегрев! Оставьте свободными хотя бы две стороны ящика на 10 секунд. Иначе потеряем 15% оплаты."
		if("fragile")
			return "Взболтана суспензия. Не двигайте ящик 16 секунд, чтобы осадок улёгся. Иначе потеряем 20% оплаты."
		if("label")
			return "Сканер не читает этикетку. Осмотрите груз и введите номер вручную (Alt+ЛКМ). За перемаркировку удержат 10%."
		if("motor")
			return "Вибрирует привод упаковщика! Alt+ЛКМ — подтянуть опоры. Гаечный ключ ускорит работу. Под угрозой 15% оплаты."
		if("smoke")
			return "Пахнет горелой изоляцией! Alt+ЛКМ — отключить блок питания до задымления. Отвёртка ускорит работу. Под угрозой 20% оплаты."
		if("butterflies")
			return "Бабочки вылупляются раньше срока! Alt+ЛКМ — натянуть сетку на вентиляцию. За потерю партии удержат 10%."
		if("flour")
			return "Лопнул мешок муки! Alt+ЛКМ — стянуть горловину, пока трюм не засыпало мукой. Под угрозой 10% оплаты."
		if("roaches")
			return "Под обшивкой шуршат тараканы. Alt+ЛКМ — поставить ловушку. За дезинсекцию удержат 15%."
		if("gyro")
			if(first_operator)
				return "Первый фиксатор на месте. Alt+ЛКМ ещё раз — закрыть второй. Напарнику хватит 4 секунд."
			return "Гироскоп сорвался с опор! Закройте оба фиксатора по очереди или работайте вдвоём одновременно (Alt+ЛКМ). Под угрозой 25% оплаты."
		if("magnet")
			return "Магнитный захват притягивает инструменты с пола! Alt+ЛКМ — сбросить питание. Мультитул ускорит работу. Под угрозой 10% оплаты."

/// Movement signals reset fragile cargo even if it returns to the same tile between audits.
/datum/overmap_freight_contract/proc/check_cargo_placement(atom/movable/payload, datum/overmap/ship/ship)
	if(!freight_payload_on_hull(payload, ship.port) || (incident == "vents" && length(cargo_exits(payload, ship)) < 2))
		stable_since = null
		return
	if(isnull(stable_since))
		stable_since = world.time
	var/required_time = incident == "vents" ? (10 SECONDS) : (16 SECONDS)
	if(world.time - stable_since >= required_time)
		resolve_incident(TRUE)

/// Only affect loose tools on the same hull. Move at most three per pulse.
/datum/overmap_freight_contract/proc/cargo_problem_pulse(atom/movable/payload, datum/overmap/ship/ship)
	switch(incident)
		if("motor", "gyro")
			payload.Shake(duration = 0.7 SECONDS)
		if("magnet")
			var/moved = 0
			for(var/obj/item/tool in view(3, payload))
				if(!isturf(tool.loc) || tool.anchored || !tool.tool_behaviour || !freight_payload_on_hull(tool, ship.port) || get_dist(tool, payload) <= 1)
					continue
				var/turf/next_tile = get_step_towards(tool, payload)
				if(next_tile && ship.port.shuttle_areas[get_area(next_tile)] && tool.Move(next_tile, get_dir(tool, next_tile)))
					moved++
					if(moved >= 3)
						break

/datum/overmap_freight_contract/proc/expire_cargo_problem(event_kind, atom/movable/payload, datum/overmap/ship/ship)
	var/penalty
	switch(event_kind)
		if("vents")
			penalty = 15
			incident_report = "Часть партии перегрелась."
		if("fragile")
			penalty = 20
			incident_report = "Суспензия испорчена тряской."
		if("label")
			penalty = 10
			incident_report = "Получатель выставил счёт за перемаркировку."
		if("motor")
			penalty = 15
			incident_report = "Привод заклинило. Потребуется замена."
		if("smoke")
			penalty = 20
			incident_report = "Блок питания сгорел."
		if("butterflies")
			penalty = 10
			incident_report = "Часть бабочек покинула инкубатор."
		if("flour")
			penalty = 10
			incident_report = "Мешок опустел."
		if("roaches")
			penalty = 15
			incident_report = "Получатель потребовал дезинсекцию."
		if("gyro")
			penalty = 25
			incident_report = "Гироскоп потерял калибровку."
		if("magnet")
			penalty = 10
			incident_report = "Защита отключила перегретую катушку."
		else
			return
	reward = round(reward * (100 - penalty) / 100)
	incident_report += " Потеряно [penalty]% оплаты."
	if(!freight_payload_on_hull(payload, ship.port))
		return
	if(event_kind == "smoke")
		do_smoke(1, payload, get_turf(payload))
		return
	if(!(event_kind in list("butterflies", "flour", "roaches")))
		return
	var/list/exits = cargo_exits(payload, ship)
	var/count = min(length(exits), event_kind == "roaches" ? 2 : 3)
	for(var/index in 1 to count)
		var/turf/open/tile = pick_n_take(exits)
		switch(event_kind)
			if("butterflies")
				new /mob/living/basic/butterfly(tile)
			if("flour")
				new /obj/effect/decal/cleanable/food/flour(tile)
			if("roaches")
				new /mob/living/basic/cockroach(tile)
