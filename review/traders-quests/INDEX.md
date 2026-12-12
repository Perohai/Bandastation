# Реестр открытых проблем Traders Quests

Исходный SHA игрового ревью: `0ad642439dfe893367b7080c266a942f519a0c1a`.
База: `e4a26bda46191e37431c39600d2c67d7a8db605f` (SpaceStation220/Primera:codex/space-overmap).
Проверенный SHA исправлений: `bc1529710dc5c972ae3770e13ffbd9d29ea222c5`.

## Открытые замечания и гипотезы

| ID | Приоритет | Категория | Статус | Гипотеза |
|---|---|---|---|---|
| [P2-015](findings/P2-015-destination-berth-contention-hypothesis.md) | P2 | Gameplay / Logic / Multiplayer | Гипотеза | Два корабля могут принять контракты к одному свободному причалу без брони назначения; второй корабль может расходовать дедлайн в ожидании |
| [P2-030](findings/P2-030-passenger-protection-flag-lifecycle.md) | P2 | Lifecycle / State / Cargo Export | Подтверждено статически | Для обычных пассажирских контрактов не запускается tracker флага защиты; Cargo Export может навсегда считать бывшего пассажира защищённым |
| [P2-031](findings/P2-031-repeated-terminal-scans-on-payload-movement.md) | P2 | Performance / Server / Hot Path | Потенциальная нагрузка | При каждом движении payload безусловно сканируется mobile_docking_ports, затем автосдача повторно разрешает core/terminal |

Подтверждённые замечания второго статического ревью устранены в рабочей ветке. Для проверки гипотезы о конкуренции за причал требуется двухкорабельная игровая сессия. Успешная сборка, выполнение UNIT_TESTS, TGUI typecheck и динамическая приёмка не подтверждены.

UX-предложения: [UX-RECOMMENDATIONS.md](UX-RECOMMENDATIONS.md).

## Ревью после реализации накладных и пассажирских изменений

SHA: `5a45b9adccbc813585a926805ff8d860c81b9b12`. База: `e4a26bda46191e37431c39600d2c67d7a8db605f` (SpaceStation220/Primera:codex/space-overmap).

| ID | Приоритет | Замечание |
|---|---|---|

Существующая гипотеза P2-015 сохранена без изменений. Исправленные записи перенесены в PROGRESS.md; динамическая проверка ожидается.

## Новое ревью SHA 9d7d8c2282e7ff69f5b62a41cbf2567bd7d79434

| ID | Приоритет | Замечание |
|---|---|---|

Все пять замечаний нового ревью реализованы и отправлены в traders-quests. Ожидается пользовательское тестирование; гипотеза P2-015 не изменялась.

## Архитектурное ревью SHA 080ba8b7d364b1d42a26f085695f6efac5cbcd91

P2-030 повторно подтверждено на текущем SHA без изменения релевантных строк. P2-031 расширено: последние коммиты добавили безусловный `manual_freight_node(payload)` в `check_validity()`, который приводит к линейному поиску среди `mobile_docking_ports` на движении payload.

Основной отчёт: [ARCHITECTURE_REVIEW.md](ARCHITECTURE_REVIEW.md) (исследованный HEAD `f34214422cd23f5f3f6d3d1ba3d22f8594317086`; безусловный вызов ноды из `check_validity` убран там же, остальная цепочка P2-031 прежняя).

| ID | Приоритет | Замечание |
|---|---|---|
| [P2-032](findings/P2-032-click-control-params-conversion.md) | P2 | Базовый `Click()` конвертирует параметры клика для любого click_intercept ради одного freight-потребителя |
| [P2-033](findings/P2-033-export-protected-passenger-scans.md) | P2 | Рекурсивная проверка защищённого пассажира на каждый атом штатного цикла экспорта, включая dry-run |
| [P2-034](findings/P2-034-crew-and-hull-resolution-rescans.md) | P2 | Экипаж и корпус разрешаются полным перебором манифеста и док-портов при каждом вызове, без индекса |
| [P2-035](findings/P2-035-ship-god-datum.md) | P2 | /datum/overmap/ship — владелец всего состояния и 62 процедур подсистемы в девяти файлах |
| [P3-036](findings/P3-036-kind-stringly-typed.md) | P3 | Вид контракта — строковые литералы в 80 местах без defines и реестра свойств |
| [P2-037](findings/P2-037-duplicated-ui-logic-and-sessions.md) | P2 | Готовность офферов и контрактов повторно считается в обоих UI; две реализации валидации сессий |
| [P3-038](findings/P3-038-large-procs-and-delivery-tail.md) | P3 | Монолитные finish/commit процедуры принятия и сдачи; дословно продублированный финал грузовой доставки |
| [P3-039](findings/P3-039-cache-policy-fragmentation.md) | P3 | Пять независимых TTL-кешей инфраструктуры без единой политики свежести |
| [P3-040](findings/P3-040-upstream-file-coupling.md) | P3 | Freight-семантика и защитные гарды в штатных файлах TG: цена при upstream-мержах |
