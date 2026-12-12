# P2-037 — Дублирование бизнес-логики готовности в UI и параллельные реализации сессий

- **ID:** P2-037
- **Приоритет:** P2
- **Категория:** Architecture / Duplication / Maintainability
- **Статус:** подтверждено статическим анализом
- **Проверяемый SHA:** `080ba8b7d364b1d42a26f085695f6efac5cbcd91`
- **База:** `e4a26bda46191e37431c39600d2c67d7a8db605f` (`SpaceStation220/Primera:codex/space-overmap`)

## Проблема

Два интерфейса (стационарная консоль и PDA-приложение) независимо вычисляют одни и те же доменные понятия: готовность оффера к принятию, готовность контракта к сдаче, кулдауны и лимиты. Третье место — `ship.freight_manifest()` — считает ещё один вариант готовности для камерного пути, который консоль затем перезаписывает своей версией для ближней сдачи.

Параллельно существуют две независимые реализации проверки сессии оператора с разной семантикой: семейство консоли (`base_session_valid` / `session_valid` / `operator_access`) и семейство PDA (`application_session_valid` / `camera_session_valid` / `bind_camera_session`). Общий знаменатель у них — только `/datum/freight_operation_session`.

## Код

- [console.dm:339–415](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/console.dm#L339-L415) — `ui_data` консоли: `canAccept/canDeliver`, готовность офферов (heavy по клетке камеры, manual по спавн-клеткам, пассажир по pending/cooldown), перезапись `ready` и `nearConsole` для контрактов.
- [manager.dm:232–310](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/manager.dm#L232-L310) — `ui_data` PDA: те же разрешения, готовность офферов по своей логике (ready через ноды и выбранную клетку), свои ключи cooldown/limit/reserved, свой набор полей манифеста.
- [ship.dm:45–97](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/ship.dm#L45-L97) — общий `freight_manifest()`: поле `ready` для камерной сдачи; консоль поверх него пересчитывает готовность для manual-пути ([console.dm:397–398](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/console.dm#L397-L398)).

Сессии:

- Консоль: [operator_access](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/console.dm#L102-L103) (близость к консоли, пульта открытость, crew), [base_session_valid](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/console.dm#L158-L161), [session_valid](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/console.dm#L229-L230); сессия создаётся с `require_on_hull = FALSE`, доступность — близостью к консоли и пристыковкой корпуса.
- PDA: [application_session_valid](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/manager.dm#L181-L186) (устройство и зритель на корпусе), [camera_session_valid](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/manager.dm#L188-L193), [bind_camera_session](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/manager.dm#L133-L176); сессии создаются с `require_on_hull = TRUE`.
- Расхождения поведения уже видны: у консоли есть действие `deliver_nearby`, у PDA его нет (manual-сдача только автоматически у терминала или кликом по терминалу); консоль при потере валидности завершает машину, PDA сохраняет приложение с состоянием missing.

## Последствия

- Изменение правила готовности (новый кулдаун, лимит, условие спавна, QM-ограничение) нужно вносить в три места: консоль, PDA и `freight_manifest()`; расхождение уже существует в деталях (источник клетки для heavy, набор причин недоступности, наличие deliver_nearby).
- Две реализации сессий означают, что усиление проверки безопасности (например, требование свежего разрешения) нужно продублировать или оно применится только к одному интерфейсу. Серверные проверки в самих операциях (`accept_freight_offer`, `deliver_*`) это компенсируют для безопасности, но UX-состояния «почему недоступно» расходятся.
- Оба `ui_data` платят за вычисления готовности при каждом обновлении (спавн-клетки, размещения, маршруты) по своим формулам.

## Причина

Интерфейсы писались как независимые адаптеры с собственной презентационной логикой готовности, вместо единого доменного запроса готовности на корабле с кодами причин для каждого UI.

## Альтернативная реализация

**Текущая реализация:** готовность и сессии считаются в каждом адаптере UI своими процедурами.

**Альтернатива:**

1. Доменные запросы на ship: `freight_offer_readiness(offer, viewer, tile)` и `freight_delivery_readiness(contract, viewer)`, возвращающие bool + код причины (`no_permission`, `no_spawn`, `passenger_pending`, `cooldown` и т.д.). Оба UI пакуют результат и мапят коды на свои тексты.
2. Сессии: единый предикат на `/datum/freight_operation_session` с параметрами режима (`require_on_hull`, `require_camera`, точка взаимодействия), а консоль и PDA остаются тонкими владельцами жизненного цикла (eye control, map view), но не критериями валидности.

**Ожидаемый эффект:** одно место изменения правила готовности и проверки сессии; UI расходятся только представлением.

**Компромиссы:** коды причин нужно поддерживать в обоих TSX; часть контекстов legitimately различается (камера консоли vs выбранная клетка PDA) и должна остаться параметрами запроса, а не пытаться унифицироваться насильно.

**Приоритет:** средний; делать попутно при следующем изменении правил готовности, чтобы не переписывать оба UI без повода.

## Проверка

Подтверждены статически: оба `ui_data`, `freight_manifest()` и оба семейства валидации сессий. Сборка, тесты и профилирование не запускались.
