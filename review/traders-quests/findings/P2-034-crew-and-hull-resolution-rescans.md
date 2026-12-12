# P2-034 — Повторное разрешение экипажа и корпуса полным перебором манифеста и списка шаттлов

- **ID:** P2-034
- **Приоритет:** P2
- **Категория:** Performance / Server / Hot Path / TGUI
- **Статус:** исправлено в `traders-quests`; ожидается пользовательское тестирование. Сборка и профилирование не выполнялись.
- **Проверяемый SHA:** `080ba8b7d364b1d42a26f085695f6efac5cbcd91`
- **База:** `e4a26bda46191e37431c39600d2c67d7a8db605f` (`SpaceStation220/Primera:codex/space-overmap`)

## Проблема

Три связанные операции без кеша или индекса каждый раз заново разрешают состав экипажа и корпус игрока:

1. `freight_crew_minds()` проходит весь манифест станции: для каждой общей записи вызывает `record_mind()`, который линейно ищет locked-запись (`locate(lock_ref) in GLOB.manifest.locked`). Сложность вызова — произведение размеров `general × locked`.
2. Страница доступа поверх этого для каждого члена экипажа вызывает `find_member()`, который снова проходит весь `general` с `record_mind()` на каждой записи. Итог раздела доступа — квадратичный обход манифеста на каждое обновление UI.
3. Для обычных (не away-mission) членов экипажа корпус определяется линейным перебором всех мобильных док-портов мира (`SSshuttle.get_containing_shuttle`) при каждой валидации сессии, а при невалидной сессии — на каждый `process_tick` программы PDA.

## Код и цепочки

- [access.dm:17–33](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/access.dm#L17-L33) — `freight_crew_minds()`: away_crew, затем `general` с `record_mind()` на запись, затем `locked`.
- [service.dm:68–72](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/command_tablet/service.dm#L68-L72) — `record_mind()`: `locate(record.lock_ref) in GLOB.manifest.locked` на каждую запись.
- [service.dm:74–80](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/command_tablet/service.dm#L74-L80) — `find_member()` снова проходит `general`.
- [access.dm:80–105](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/access.dm#L80-L105) — `freight_access_data()`: `freight_crew_minds()` плюс `find_member()` на каждого члена; данные страницы доступа пересобираются на каждое обновление TGUI, пока капитан держит страницу открытой (обновления инициирует `process_tick` приложения раз в секунду).
- [access.dm:176–201](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/access.dm#L176-L201) — `notify_freight_crew()`: полный `freight_crew_minds()` на каждое уведомление плюс рекурсивный `get_all_contents_type(/obj/item/modular_computer)` на каждого члена экипажа; завершение контракта уведомляет дважды (обычное и FINANCE_VIEW), то есть скан манифеста выполняется дважды.
- [manager.dm:49–65](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/manager.dm#L49-L65) — `overmap_freight_hull_for_user()`: для не-away экипажа `SSshuttle.get_containing_shuttle(user)`.
- [shuttle.dm:858–863](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/code/controllers/subsystem/shuttle.dm#L858-L863) — перебор всех мобильных док-портов с `is_in_shuttle_bounds()` на каждый.
- [manager.dm:181–186](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/manager.dm#L181-L186) — `application_session_valid()` вызывает разрешение корпуса при каждой валидации (ui_data, ui_act, process_tick).
- [manager.dm:422–456](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/manager.dm#L422-L456) — при невалидной сессии `process_tick` повторяет `bind_camera_session()` на каждом тике программы (для обычного экипажа — с перебором док-портов), пока зритель не окажется на корабле.

## Последствия

- Капитан на открытой странице доступа платит квадратичный проход по манифесту каждую секунду обновления; при росте населения станции (`general`/`locked` по ~50–120 записей) это десятки тысяч сравнений в секунду на одного зрителя.
- Каждое событие контракта (принятие, провал, сдача, инцидент, доступ) платит полный скан манифеста и рекурсию по содержимому тел экипажа; завершение — дважды.
- Открытое приложение PDA у зрителя вне корабля повторяет перебор всех док-портов мира на каждый тик программы, включая зрителей вообще без доступа к логистике.
- Все три операции не имеют кеша и не используют уже имеющиеся связи: mind уже знает свой `away_mission_ship`, а манифест записей изменяется редко (подключение/отключение персонажей).

## Причина

Экипаж и корпус заново разрешаются из авторитетных реестров на каждый вызов вместо одного индекса «mind → запись манифеста» и «z-уровень → корпус», построенного при изменении реестра. Away-путь уже частично решает задачу через `away_mission_ship` на mind, но обычный экипаж идёт полным путём.

## Альтернативная реализация

**Текущая реализация:** разрешение через полные переборы манифеста (crew_minds, find_member на члена) и списка док-портов (корпус пользователя) при каждом вызове.

**Альтернатива:**

1. Дешёвая часть без кеша: собрать индекс записей манифеста одним проходом в `freight_access_data()` (mind → record) вместо `find_member()` в цикле — сложность падает с `M × G × L` до `G × L`, инвалидация не нужна.
2. Для `freight_crew_minds()` — кеш списка на корабле с инвалидацией по событиям изменения манифеста/away_crew (или короткий TTL с явным сбросом при смене состава), а не пересборка на уведомление.
3. Для корпуса обычного экипажа — индекс «z → мобильный порт» из того же итератора док-портов один раз при bind, либо установка weakref корпуса на mind при посадке аналогично away-пути; повторные попытки bind при невалидной сессии ограничить backoff (как уже сделано для auto-delivery retry в контрактах).

**Ожидаемый эффект:** страница доступа и уведомления становятся линейными по размеру экипажа, а не по размеру манифеста станции; off-ship зрители не платят перебор док-портов каждый тик.

**Компромиссы:** кеш экипажа требует аккуратной инвалидации при смене состава (риск устаревшего списка прав — поэтому TTL/событийный сброс вместо постоянного кеша); пункт 3 затрагивает жизненный цикл mind.

**Приоритет:** средний; самым дешёвым и безопасным первым шагом является пункт 1.

## Проверка

Подтверждены статически: реализации `freight_crew_minds`, `record_mind`, `find_member`, `overmap_freight_hull_for_user`, `get_containing_shuttle` и частоты вызовов из `freight_access_data`, уведомлений, валидаций сессии и `process_tick`. Профилирование, DreamMaker и игровые сценарии не запускались.


## Реализация

Коммиты [`c6f9766e`](https://github.com/Perohai/Bandastation/commit/c6f9766e6b1322451989679b549c363f9d100990) и [`3ce7419f`](https://github.com/Perohai/Bandastation/commit/3ce7419fa31f59498d8f605b3e8ffed97971772d) реализовали общий линейный индекс `mind → manifest record`, TTL-снимок экипажа, weakref корпуса в mind, suspend/refresh PDA и уведомления только капитану/квартирмейстеру. Поиск корпуса не выполняется на каждом process_tick; обход компьютеров каждого моба заменён weakref активной программы.
