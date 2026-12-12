# P3-038 — Крупные процедуры принятия/сдачи и дублирующийся хвост завершения доставки

- **ID:** P3-038
- **Приоритет:** P3
- **Категория:** Maintainability / Duplication
- **Статус:** подтверждено статическим анализом
- **Проверяемый SHA:** `080ba8b7d364b1d42a26f085695f6efac5cbcd91`
- **База:** `e4a26bda46191e37431c39600d2c67d7a8db605f` (`SpaceStation220/Primera:codex/space-overmap`)

## Проблема

Ключевые транзакции принятия и сдачи реализованы длинными процедурами, где в одном теле смешаны фазы резерва, опроса, спавна, владения ключом, отката и уведомлений. Финал успешной грузовой доставки при этом продублирован дословно в камерном и ручном путях, а уведомления о завершении частично дублируются с общими уведомлениями из `complete()`.

## Код

- [acceptance.dm:152–231](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/acceptance.dm#L152-L231) — `finish_freight_accept()` (~80 строк): проверка резерва, ghost-poll с фильтрами и роллом риска, повторные валидации маршрута, спавн трёх видов, commit, откат при исключении, уведомления.
- [acceptance.dm:13–100](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/acceptance.dm#L13-L100) — `commit_freight_payload()` (~88 строк): те же фазы плюс владение ключом через `PossessByPlayer`, восстановление оффера в исходную позицию при провале и различное поведение при уже переданном ключе.
- [delivery.dm:238–305](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/delivery.dm#L238-L305) — `finish_manual_freight_delivery()`: враждебный, обычный пассажирский (consent, ghostize, отзыв) и грузовой хвосты в одном теле.
- Дословный дубль финала грузовой доставки: [delivery.dm:61–66](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/delivery.dm#L61-L66) (камерный путь) и [delivery.dm:299–304](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/delivery.dm#L299-L304) (ручной путь) — одинаковые построение `standing_label` и сообщение оператору; при этом `complete()` сам уведомляет экипаж и FINANCE_VIEW ([contract.dm:414–416](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/contract.dm#L414-L416)), то есть оператор получает завершение дважды в разной форме.
- Для контекста: `ui_data()` консоли — [console.dm:339–415](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/console.dm#L339-L415), PDA — [manager.dm:232–317](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/manager.dm#L232-L317).

## Последствия

- Правка одной фазы (например, порядка владение→commit при исключении) требует чтения всего тела и всех его revalidate-точек; риск регрессии в соседней фазе высок, что уже проявлялось как compile-регрессия в блоке опроса пассажиров на SHA `953a5b6` (исправлена коммитом `1a576008d26` вне этого ревью).
- Дублирующийся финал доставки при изменении текста/репутации правится в двух местах; уведомления экипажа и оператора расходятся по форме при одном событии.
- Юнит-тесты вынуждены повторять длинные фикстуры вокруг целых процедур, а не фаз.

## Причина

Транзакции росли инкрементально вокруг одного входа (`finish_*`), и каждая новая фаза (poll, consent, откаты, отзывы) добавлялась в то же тело вместо выделения подпроцедуры фазы.

## Альтернативная реализация

**Текущая реализация:** монолитные `finish_*`/`commit_*` процедуры с фазами внутри.

**Альтернатива:**

1. Выделить общий финал доставки груза в один хелпер на корабле (`announce_freight_delivery(user, contract)`) и убрать дубль; решить, кто владеет уведомлением оператора — путь доставки или `complete()`, но не оба.
2. Разрезать `finish_manual_freight_delivery()` по веткам-продажи: `finish_manual_passenger_delivery()` и `finish_manual_cargo_delivery()` под общим входом с валидацией.
3. В принятии выделить фазы опроса пассажира и спавна в отдельные процедуры с явным результатом (chosen + mind snapshot сейчас живут локально в теле).

**Ожидаемый эффект:** фазы тестируются и правятся изолированно; текст завершения в одном месте.

**Компромиссы:** при разрезании легко потерять одну из повторных revalidate-проверок после yield — нужны существующие тесты на каждый путь до рефактора; выгода только при дальнейших изменениях этих путей.

**Приоритет:** низкий; делать только попутно с функциональными правками тех же процедур.

## Проверка

Подтверждены статически: размеры и состав процедур, дословный дубль финала. Сборка и тесты не запускались.
