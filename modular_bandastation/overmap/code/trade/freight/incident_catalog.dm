/// Shared incident definitions. A zero weight excludes the event from that cargo pool.
/proc/freight_incident_catalog()
	var/static/list/events = list(
		"pressure" = list(
			"tier" = "major", "weight" = 2,
			"description" = "Давление растёт! В полёте груз может взорваться. Alt+ЛКМ по грузу — сбросить давление.",
		),
		"seal" = list(
			"tier" = "major", "weight" = 4,
			"description" = "Разошлись крепления! Alt+ЛКМ по грузу — закрепить обшивку до потери пломбы.",
		),
		"flood" = list(
			"tier" = "major", "weight" = 2,
			"description" = "Затопление упаковки! Alt+ЛКМ — перекрыть подачу, затем осушить отсек. Под угрозой 65% оплаты.",
			"followup" = "Подача перекрыта. Alt+ЛКМ — осушить отсек. Свободная сторона ускорит слив. Иначе потеряем 30%.",
		),
		"cascade" = list(
			"tier" = "major", "weight" = 2,
			"description" = "Отказ контроллера! Alt+ЛКМ — включить резерв, затем перезапустить систему. Без резерва партия погибнет.",
			"followup" = "Резерв включён. Alt+ЛКМ — перезапустить контроллер. Иначе потеряем 35%.",
		),
		"ticking" = list(
			"tier" = "major", "weight" = 1, "crate_only" = TRUE,
			"description" = "Ящик взорвётся! Выбросьте его за борт. Вскрытие и стыковка не остановят отсчёт.",
		),
		"rats" = list(
			"tier" = "major", "weight" = 3, "crate_only" = TRUE,
			"description" = "Крысы прогрызли обшивку! Alt+ЛКМ — закрыть дыру, пока не разбежались остальные.",
		),
		"stowaway" = list(
			"tier" = "major", "weight" = 4, "crate_only" = TRUE,
			"description" = "Изнутри стучат и просят выпустить. Освободите место рядом с ящиком. Не срывайте пломбу!",
		),
		"monkeys" = list(
			"tier" = "major", "weight" = 2, "crate_only" = TRUE,
			"description" = "Из клетки сбежала обезьяна! Alt+ЛКМ — закрыть защёлку, пока не выбрались остальные.",
		),
		"spiders" = list(
			"tier" = "major", "weight" = 2, "crate_only" = TRUE,
			"description" = "В обшивке паучье гнездо! Alt+ЛКМ — заклеить щель.",
		),
		"organism" = list(
			"tier" = "major", "weight" = 1, "crate_only" = TRUE,
			"description" = "Биоконтейнер треснул. Alt+ЛКМ — герметизировать колбу, пока образец не выбрался.",
		),
		"fire" = list(
			"tier" = "major", "weight" = 2,
			"description" = "Горит упаковка! Потушите груз огнетушителем, иначе потеряем 40% оплаты.",
		),
		"radiation" = list(
			"tier" = "major", "weight" = 2,
			"description" = "Трещина в радиационной защите! Alt+ЛКМ — опустить защитный экран. При отказе защиты произойдёт выброс.",
		),
		"cryo" = list(
			"tier" = "major", "weight" = 2, "crate_only" = TRUE,
			"description" = "Вскрывается криокапсула! Освободите место рядом с ящиком.",
		),
		"fugitive" = list(
			"tier" = "major", "weight" = 2, "crate_only" = TRUE,
			"description" = "Изнутри стучат и просят выпустить. Освободите место рядом с ящиком. Не срывайте пломбу!",
		),
		"cache" = list(
			"tier" = "major", "weight" = 2, "crate_only" = TRUE,
			"description" = "В наружном кармане контрабанда. Alt+ЛКМ — задекларировать или забрать. Без ответа карман опечатают.",
		),
		"surplus" = list(
			"tier" = "bonus", "weight" = 1,
			"description" = "Ошибка комплектации! Отправитель разрешил забрать лишний комплект. Alt+ЛКМ — снять его с упаковки.",
		),
		"leak" = list(
			"tier" = "minor", "weight" = 5,
			"description" = "Течёт хладагент! Осторожно, скользко. Alt+ЛКМ — перекрыть клапан, иначе потеряем 25% оплаты.",
		),
		"label" = list(
			"tier" = "minor", "weight" = 9,
			"description" = "Сканер не читает этикетку. Осмотрите груз и введите номер вручную (Alt+ЛКМ). За перемаркировку удержат 10%.",
			"penalty" = 10, "failure" = "Получатель выставил счёт за перемаркировку.",
		),
		"motor" = list(
			"tier" = "minor", "weight" = 12, "cold_weight" = 8, "tool" = TOOL_WRENCH,
			"description" = "Вибрирует привод упаковщика! Alt+ЛКМ — подтянуть опоры. Гаечный ключ ускорит работу. Под угрозой 15% оплаты.",
			"penalty" = 15, "failure" = "Привод заклинило. Потребуется замена.",
		),
		"smoke" = list(
			"tier" = "minor", "weight" = 4, "tool" = TOOL_SCREWDRIVER,
			"description" = "Пахнет горелой изоляцией! Alt+ЛКМ — отключить блок питания до задымления. Отвёртка ускорит работу. Под угрозой 20% оплаты.",
			"penalty" = 20, "failure" = "Блок питания сгорел.",
		),
		"butterflies" = list(
			"tier" = "minor", "weight" = 0, "cold_weight" = 10,
			"description" = "Бабочки вылупляются раньше срока! Alt+ЛКМ — натянуть сетку на вентиляцию. За потерю партии удержат 10%.",
			"penalty" = 10, "failure" = "Часть бабочек покинула инкубатор.",
		),
		"flour" = list(
			"tier" = "minor", "weight" = 0, "cold_weight" = 8,
			"description" = "Лопнул мешок муки! Alt+ЛКМ — стянуть горловину, пока трюм не засыпало мукой. Под угрозой 10% оплаты.",
			"penalty" = 10, "failure" = "Мешок опустел.",
		),
		"roaches" = list(
			"tier" = "minor", "weight" = 4,
			"description" = "Под обшивкой шуршат тараканы. Alt+ЛКМ — поставить ловушку. За дезинсекцию удержат 15%.",
			"penalty" = 15, "failure" = "Получатель потребовал дезинсекцию.",
		),
		"gyro" = list(
			"tier" = "minor", "weight" = 12, "cold_weight" = 7,
			"description" = "Гироскоп сорвался с опор! Закройте оба фиксатора по очереди или работайте вдвоём одновременно (Alt+ЛКМ). Под угрозой 25% оплаты.",
			"followup" = "Первый фиксатор на месте. Alt+ЛКМ ещё раз — закрыть второй. Напарнику хватит 4 секунд.",
			"penalty" = 25, "failure" = "Гироскоп потерял калибровку.",
		),
		"magnet" = list(
			"tier" = "minor", "weight" = 7, "tool" = TOOL_MULTITOOL,
			"description" = "Магнитный захват притягивает инструменты с пола! Alt+ЛКМ — сбросить питание. Мультитул ускорит работу. Под угрозой 10% оплаты.",
			"penalty" = 10, "failure" = "Защита отключила перегретую катушку.",
		),
		"battery" = list(
			"tier" = "minor", "weight" = 7,
			"description" = "Резервное питание на исходе. Alt+ЛКМ — переключить питание или отключить часть секций. Под угрозой 30% оплаты.",
		),
		"sorting" = list(
			"tier" = "minor", "weight" = 6,
			"description" = "Сбилась сортировка. Осмотрите груз и введите номер секции с мигающей лампой через Alt+ЛКМ. Удержание за пересорт — 15%.",
		),
		"cold" = list(
			"tier" = "minor", "weight" = 0, "cold_weight" = 12,
			"description" = "Разморозка! Alt+ЛКМ по грузу — включить резерв или изолировать секцию с удержанием 15%. Иначе оплата снизится вдвое.",
		),
		"vents" = list(
			"tier" = "minor", "weight" = 8, "crate_only" = TRUE,
			"description" = "Перегрев! Оставьте свободными хотя бы две стороны ящика на 10 секунд. Иначе потеряем 15% оплаты.",
			"penalty" = 15, "failure" = "Часть партии перегрелась.",
		),
		"fragile" = list(
			"tier" = "minor", "weight" = 8, "crate_only" = TRUE,
			"description" = "Взболтана суспензия. Не двигайте ящик 16 секунд, чтобы осадок улёгся. Иначе потеряем 20% оплаты.",
			"penalty" = 20, "failure" = "Суспензия испорчена тряской.",
		),
		"sample" = list(
			"tier" = "bonus", "weight" = 1,
			"description" = "Открыто окно телеметрии. Alt+ЛКМ по грузу — записать данные за дополнительные 25%.",
		),
		"calibration" = list(
			"tier" = "bonus", "weight" = 1,
			"description" = "Заказчик собирает данные. Alt+ЛКМ — снять два показания с интервалом от 10 секунд. Премия 15%.",
			"followup" = "После прогрева повторите замер через Alt+ЛКМ. За пару показаний доплатят 15%.",
		),
	)
	return events

/proc/freight_incident_definition(id)
	var/list/events = freight_incident_catalog()
	return events[id]

/// Build each combination once per shift. Callers must not mutate a shared pool.
/proc/freight_incident_pool(tier, crate, cold)
	var/static/list/pools = list()
	var/key = "[tier]:[crate]:[cold]"
	if(pools[key])
		return pools[key]
	var/list/events = freight_incident_catalog()
	var/list/weights = list()
	for(var/id in events)
		var/list/event = events[id]
		if(event["tier"] != tier || (event["crate_only"] && !crate))
			continue
		var/weight = cold && !isnull(event["cold_weight"]) ? event["cold_weight"] : event["weight"]
		if(weight > 0)
			weights[id] = weight
	pools[key] = weights
	return weights
