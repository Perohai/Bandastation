# P2-031 — Повторные свежие поиски торговой инфраструктуры в обработчике движения payload

- **ID:** P2-031
- **Приоритет:** P2
- **Категория:** Performance / Server / Hot Path
- **Статус:** исправлено в `traders-quests`; ожидается пользовательское тестирование. Сборка и нагрузочное профилирование не выполнялись.
- **Проверяемый SHA:** `f34214422cd23f5f3f6d3d1ba3d22f8594317086`
- **База:** `e4a26bda46191e37431c39600d2c67d7a8db605f` (`SpaceStation220/Primera:codex/space-overmap`)

## Проблема

Для активного контракта обработчик `COMSIG_MOVABLE_MOVED` запускает `try_auto_manual_delivery()` при каждом перемещении payload. `terminal_handoff_allowed` включён по умолчанию.

В актуальном HEAD проверка `manual_freight_node(payload)` уже правильно помещена внутрь ветки для payload вне собственного hull. Предыдущая лишняя линейная проверка содержащего shuttle для груза на борту исправлена коммитом `f34214422cd`.

Однако автоматическая сдача по-прежнему запускается для каждого движения, в том числе когда payload находится на hull или текущий узел не совпадает с destination. До проверки фактической возможности сдачи код несколько раз выполняет свежий поиск торгового ядра и терминала.

## Код и цепочка вызовов

- [contract.dm:163–174](https://github.com/Perohai/Bandastation/blob/f34214422cd23f5f3f6d3d1ba3d22f8594317086/modular_bandastation/overmap/code/trade/freight/contract.dm#L163-L174) — `payload_moved()` запускается сигналом перемещения, проверяет контракт и вызывает auto-delivery.
- [contract.dm:177–191](https://github.com/Perohai/Bandastation/blob/f34214422cd23f5f3f6d3d1ba3d22f8594317086/modular_bandastation/overmap/code/trade/freight/contract.dm#L177-L191) — сначала выполняется `manual_freight_terminal(TRUE)`, затем повторно `manual_freight_at_terminal(..., TRUE)`; до поиска нет дешёвой проверки нахождения payload вне hull и совпадения текущего узла с destination.
- [contract.dm:222–233](https://github.com/Perohai/Bandastation/blob/f34214422cd23f5f3f3d1ba3d22f8594317086/modular_bandastation/overmap/code/trade/freight/contract.dm#L222-L233) — тот же автоматический путь вызывается периодическим аудитом.
- [contract.dm:315–321](https://github.com/Perohai/Bandastation/blob/f34214422cd23f5f3f3d1ba3d22f8594317086/modular_bandastation/overmap/code/trade/freight/contract.dm#L315-L321) — текущая версия вызывает `manual_freight_node()` только если payload уже не находится на hull. Исправление последнего коммита снимает дополнительный O(M)-поиск содержащего shuttle для обычного движения по кораблю.
- [delivery.dm:70–73](https://github.com/Perohai/Bandastation/blob/f34214422cd23f5f3f3d1ba3d22f8594317086/modular_bandastation/overmap/code/trade/freight/delivery.dm#L70-L73) — `manual_freight_terminal()` сначала вызывает `freight_current_outpost(fresh)`, затем отдельно разрешает терминал.
- [delivery.dm:132–145](https://github.com/Perohai/Bandastation/blob/f34214422cd23f5f3f3d1ba3d22f8594317086/modular_bandastation/overmap/code/trade/freight/delivery.dm#L132-L145) — `manual_freight_at_terminal()` повторно вызывает `manual_freight_terminal(fresh)`, а затем безусловно использует `freight_current_outpost(TRUE)` в финальном условии.
- [routes.dm:15–62](https://github.com/Perohai/Bandastation/blob/f34214422cd23f5f3f6d3d1ba3d22f8594317086/modular_bandastation/overmap/code/trade/freight/routes.dm#L15-L62) — core/terminal lookup перечисляют типизированные списки соответствующих машин; terminal lookup дополнительно повторно ищет core.
- [routes.dm:66–76](https://github.com/Perohai/Bandastation/blob/f34214422cd23f5f3f6d3d1ba3d22f8594317086/modular_bandastation/overmap/code/trade/freight/routes.dm#L66-L76) — получение текущего узла отдельно разрешает core и terminal.
- [defines.dm:143–144](https://github.com/Perohai/Bandastation/blob/f34214422cd23f5f3f6d3d1ba3d22f8594317086/modular_bandastation/overmap/code/defines.dm#L143-L144) — периодический аудит выполняется с интервалом 2 секунды; максимум активных контрактов — 4.

В валидном docked-сценарии один вызов `manual_freight_terminal(TRUE)` может перечислить типизированные списки core/terminal пять раз: `freight_current_outpost(TRUE)` ищет core, затем terminal lookup повторно ищет core и terminal; после этого сам `manual_freight_terminal()` ещё раз разрешает terminal. Следующий вызов из `manual_freight_at_terminal()` повторяет этот путь. Для payload вне hull финальная проверка добавляет ещё один свежий поиск текущего узла. Таким образом, до проверки оператора получается примерно 10 перечислений типизированных списков на одно движение payload на hull и до 13 для payload вне hull.

`SSmachines.get_machines_by_type_and_subtypes()` использует списки зарегистрированных машин соответствующих типов и подтипов; речь не о полном переборе всех объектов мира. Для payload вне hull дополнительно остаётся `manual_freight_node()` → `SSshuttle.get_containing_shuttle()`, который перебирает `mobile_docking_ports`; после `f34214422cd` этот поиск выполняется только в off-hull ветке.

## Последствия

- При стоянке на торговом узле каждое движение активного payload может запускать повторное разрешение одних и тех же core/terminal.
- Проверки выполняются даже тогда, когда payload остаётся на борту, либо когда корабль стоит у исходного узла, отличного от назначения.
- Аудит дополнительно повторяет автоматическую проверку каждые две секунды.
- `auto_delivery_retry_at` устанавливается только после нахождения подходящего оператора; неуспешные проверки не получают backoff и повторяются при следующих движениях/аудитах.

При лимите в четыре активных контракта абсолютная нагрузка ограничена, однако частота движения мобов может быть значительно выше частоты контрактных операций. Реальное влияние зависит от числа торговых узлов и активности пассажиров; без профилирования нельзя утверждать, что уже наблюдаются серверные лаги.

## Рекомендуемая альтернатива

1. В `try_auto_manual_delivery()` до свежего поиска проверить, что payload вне hull и текущий узел совпадает с `destination_name`.
2. Для обнаружения кандидата использовать кэшированный узел/терминал; выполнять свежую проверку один раз перед фактической сдачей.
3. Передавать разрешённые `terminal` и `outpost` в `manual_freight_at_terminal()`, не запрашивать те же объекты повторно.
4. Согласовать `fresh` с фактической семантикой метода: сейчас `manual_freight_at_terminal(..., fresh = FALSE)` всё равно выполняет `freight_current_outpost(TRUE)`.
5. Добавить ограничение повторных неуспешных auto-delivery попыток, не задерживая штатную ручную сдачу.

## Проверка

Подтверждена статическая цепочка вызовов. Последний коммит рабочей ветки устранил безусловный поиск содержащего shuttle для payload на hull, но не повторные fresh core/terminal lookups в auto-delivery. Нагрузочное профилирование, DreamMaker, UNIT_TESTS и игровой сценарий не запускались.


## Реализация

Исправлено и опубликовано в `traders-quests`.

- Коммит [`eb3af75fa868c36e686354b1367d08f3e2841d38`](https://github.com/Perohai/Bandastation/commit/eb3af75fa868c36e686354b1367d08f3e2841d38) удалил `try_auto_manual_delivery()`, `auto_delivery_retry_at`, вызов из `payload_moved()` и вызов из `audit()`.
- Ручная сдача осталась единственным способом завершения доставки; согласие пассажира, добровольность высадки, проверка прав и серверная валидация сохранены.
- Введён общий контекст ручной сдачи: текущий узел, core и terminal. `overmap_freight_resolve_infrastructure()` разрешает core один раз и передаёт его в поиск terminal.
- Контекст передаётся по цепочке ручной сдачи; после асинхронного запроса согласия пассажира он разрешается повторно.
- Коммиты [`1affdb1a`](https://github.com/Perohai/Bandastation/commit/1affdb1a399d0c83667e4d346513c2b3ba4fa902) и [`34b75ad3`](https://github.com/Perohai/Bandastation/commit/34b75ad36e3b17c91796c80c1b9788ca23db0215) устранили лишние проверки контекста и повторные разрешения в UI-циклах.

Проверка выполнена статически. Тесты, сборка, CI и игровой сценарий не запускались.
