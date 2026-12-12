# P2-031 — Повторное сканирование торговой инфраструктуры в обработчике движения payload

- **ID:** P2-031
- **Приоритет:** P2
- **Категория:** Performance / Server / Hot Path
- **Статус:** потенциальная нагрузка; цепочка вызовов подтверждена статически, фактическая стоимость требует профилирования
- **Проверяемый SHA:** `080ba8b7d364b1d42a26f085695f6efac5cbcd91` (повторно проверено после трёх последующих коммитов)
- **База:** `e4a26bda46191e37431c39600d2c67d7a8db605f` (`SpaceStation220/Primera:codex/space-overmap`)

## Проблема

Для активного контракта обработчик `COMSIG_MOVABLE_MOVED` вызывает `try_auto_manual_delivery()` при каждом перемещении payload. `terminal_handoff_allowed` по умолчанию включён.

В актуальном HEAD к цепочке добавлен ещё один поиск: `check_validity()` безусловно вычисляет `current_node = ship.manual_freight_node(payload)` до проверки, находится ли payload на собственном hull. Для docked-сценария `manual_freight_node()` вызывает `SSshuttle.get_containing_shuttle()`, который линейно перебирает `mobile_docking_ports`. Затем `payload_moved()` запускает автоматическую сдачу, которая повторно ищет торговое ядро и терминал.

## Код и цепочка вызовов

- [contract.dm:163–174](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/contract.dm#L163-L174) — `payload_moved()` вызывается сигналом перемещения и запускает автоматическую сдачу.
- [contract.dm:177–191](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/contract.dm#L177-L191) — сначала выполняется `manual_freight_terminal(TRUE)`, затем повторно `manual_freight_at_terminal(..., TRUE)`. До поиска нет дешёвой проверки, что payload уже покинул hull или что текущий узел совпадает с destination.
- [contract.dm:222–233](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/contract.dm#L222-L233) — тот же автоматический путь вызывается периодическим аудитом.
- [contract.dm:310–318](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/contract.dm#L310-L318) — безусловное вычисление `current_node` до проверки hull.
- [delivery.dm:77–90](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/delivery.dm#L77-L90) — `manual_freight_node()` вызывает `SSshuttle.get_containing_shuttle(payload)`.
- [shuttle.dm:858–863](https://github.com/SpaceStation220/Primera/blob/e4a26bda46191e37431c39600d2c67d7a8db605f/code/controllers/subsystem/shuttle.dm#L858-L863) — штатный метод линейно перебирает `mobile_docking_ports`.
- [delivery.dm:70–73](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/delivery.dm#L70-L73) — `manual_freight_terminal()` сначала вызывает `freight_current_outpost(fresh)`, затем отдельно разрешает терминал.
- [delivery.dm:132–145](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/delivery.dm#L132-L145) — `manual_freight_at_terminal()` повторно вызывает `manual_freight_terminal(fresh)`, а затем безусловно использует `freight_current_outpost(TRUE)` в финальном условии.
- [routes.dm:15–62](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/routes.dm#L15-L62) — core/terminal lookup обходят индексированные списки соответствующих типов машин; terminal lookup дополнительно повторно ищет core.
- [routes.dm:66–76](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/routes.dm#L66-L76) — получение текущего узла отдельно разрешает core и terminal.
- [defines.dm:143–144](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/defines.dm#L143-L144) — периодический аудит работает с интервалом 2 секунды, максимум активных контрактов — 4.

В валидном docked-сценарии сначала выполняется дополнительный линейный поиск среди всех `mobile_docking_ports` даже для payload на собственном hull. Затем один вызов `manual_freight_terminal(TRUE)` может перечислить типизированные списки core/terminal пять раз: `freight_current_outpost(TRUE)` ищет core, затем terminal lookup повторно ищет core и terminal; после этого сам `manual_freight_terminal()` ещё раз разрешает terminal. Следующий вызов из `manual_freight_at_terminal()` повторяет этот путь. Для payload вне hull финальная проверка добавляет ещё один свежий поиск текущего узла. Таким образом, до проверки оператора получается примерно 10–13 перечислений типизированных списков core/terminal на одно событие движения, дополнительно к линейному поиску содержащего shuttle.

`SSmachines.get_machines_by_type_and_subtypes()` строит список из зарегистрированных машин соответствующих типов и подтипов; речь не о полном переборе всех объектов мира. Размер списков ограничен числом торговых ядер и терминалов, но повторная работа происходит в событийном hot path.

## Последствия

- При стоянке на торговом узле каждый шаг пассажира или перемещаемого груза может запускать повторное разрешение одних и тех же объектов.
- Проверки выполняются и тогда, когда payload всё ещё находится на борту, либо когда корабль стоит у исходного узла, отличного от назначения.
- Аудит дополнительно повторяет автоматическую проверку каждые две секунды.
- `auto_delivery_retry_at` устанавливается только после нахождения подходящего оператора; неуспешные проверки не получают backoff и повторяются при следующих движениях/аудитах.

При лимите в четыре активных контракта абсолютная нагрузка ограничена, однако частота движения мобов может быть значительно выше частоты контрактных операций. Реальное влияние зависит от числа торговых узлов и активности пассажиров; без профилирования нельзя утверждать, что уже наблюдаются серверные лаги.

## Рекомендуемая альтернатива

1. В `check_validity()` вычислять `manual_freight_node()` только после проверки, что payload не находится на собственном hull; для обычного груза не выполнять поиск узла без необходимости.
2. До поиска инфраструктуры в auto-delivery проверить, что payload уже не находится на hull и текущий торговый узел совпадает с `destination_name`.
3. Для обнаружения кандидата использовать кэшированный узел/терминал; выполнять свежую проверку один раз перед фактической сдачей.
4. Передавать разрешённые `terminal` и `outpost` в `manual_freight_at_terminal()`, не запрашивать те же объекты повторно.
5. Согласовать `fresh` с фактической семантикой метода: сейчас `manual_freight_at_terminal(..., fresh = FALSE)` всё равно выполняет `freight_current_outpost(TRUE)`.
6. Добавить ограничение повторных неуспешных auto-delivery попыток, не задерживая штатную ручную сдачу.

## Проверка

Подтверждена статическая цепочка вызовов. Нагрузочное профилирование, DreamMaker, UNIT_TESTS и игровой сценарий не запускались.
