# P2-032 — Конвертация параметров клика для всех click_intercept в базовом Click()

- **ID:** P2-032
- **Приоритет:** P2
- **Категория:** Performance / Server / Hot Path / Upstream Coupling
- **Статус:** исправлено в `traders-quests`; ожидается пользовательское тестирование. Сборка и профилирование не выполнялись.
- **Проверяемый SHA:** `080ba8b7d364b1d42a26f085695f6efac5cbcd91`
- **База:** `e4a26bda46191e37431c39600d2c67d7a8db605f` (`SpaceStation220/Primera:codex/space-overmap`)

## Проблема

Для единственного потребителя — перехвата кликов PDA-приложения Freight Manager — в базовый `Click()` (`code/_onclick/click.dm`) добавлена безусловная для всех пользователей конвертация строки параметров: при любом установленном `usr.click_intercept` каждый клик проходит `params2list(params)`, запись ключа `click-control` и обратное `list2params(...)`.

Условие не проверяет тип перехватчика: платят все активные click_intercept системы, включая штатные camera_advanced-консоли, buildmode, silicon-камеру, заклинания, удалённое управление турелью и подставку центкома.

## Код и цепочки

- [click.dm:49–53](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/code/_onclick/click.dm#L49-L53) — инъекция `click-control` при любом `usr?.click_intercept`, перед штатным `usr.ClickOn(src, params)`.
- [manager.dm:479–492](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/manager.dm#L479-L492) — единственный потребитель ключа: `on_map_click()` сверяет `click-control` с `assigned_map` грузовой камеры.
- Штатные установки перехватчика: [camera_advanced.dm:432](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/code/game/machinery/computer/camera_advanced.dm#L432), [buildmode.dm:37](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/code/modules/buildmode/buildmode.dm#L37), [silicon_camera.dm:29](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/code/modules/photography/camera/silicon_camera.dm#L29).

## Последствия

- Каждый клик моба с любым активным перехватчиком выполняет разбор и пересборку строки параметров (аллокация списка и строки) в пути, который до этого был прямым вызовов `ClickOn`.
- Режимы с интенсивными кликами — камера ИИ/безопасности в camera_advanced, buildmode админа, прицеливание заклинаниями — получают накладные расходы без отношения к Traders Quests.
- Все нижележащие `ClickOn`/перехватчики получают в `params` дополнительный ключ `click-control`; штатные потребители его игнорируют, но контракт параметров клика в upstream-файле изменён ради одного модуля.
- Абсолютная стоимость одной конвертации мала; риск — частота кликов у штатных режимов приёма. Без профилирования нельзя утверждать наблюдаемый лаг.

## Причина

BYOND `Click(location, control, params)` не пробрасывает `control` в `ClickOn` дальше сигнального вызова. Freight Managerу нужен именно нативный control для отсечения кликов вне своей map_view. Вместо локальной проверки типа перехватчика инъекция выполнена для всех перехватчиков на уровне базового обработчика клика.

## Альтернативная реализация

**Текущая реализация:** в `Click()` при любом `click_intercept` параметры разбираются, дополняются ключом и собираются обратно.

**Проблема:** стоимость и изменение контракта платят все штатные режимы перехвата.

**Альтернатива:** выполнять инъекцию только для перехватчика Freight Manager — `istype(usr.click_intercept, /datum/click_intercept/freight_manager)` — либо передавать control через временное поле на мобе/датуме перехватчика, не трогая `params` для остальных. Типовая проверка на клик несоизмеримо дешевле полного разбора строки.

**Ожидаемый эффект:** штатные режимы перехвата возвращаются к исходному пути; freight-путь сохраняет проверку map control. Заодно снимается одна точка трения при мержах upstream в `click.dm`.

**Компромиссы:** проверка типа связывает базовый файл с типом модуля (уже связано наличием ключа); поле на мобе потребовало бы очистки после клика.

**Приоритет:** средний; правка локальна и не меняет поведение Freight Manager.

## Проверка

Подтверждены статически: место инъекции, единственный потребитель ключа и перечень штатных пользователей click_intercept. Профилирование кликов, DreamMaker и игровые сценарии не запускались.


## Реализация

Коммит [`6a81cdb4507859deccd9ef434acdf8929d19ec90`](https://github.com/Perohai/Bandastation/commit/6a81cdb4507859deccd9ef434acdf8929d19ec90) локализовал преобразование параметров клика проверкой `istype(usr?.click_intercept, /datum/click_intercept/freight_manager)`. Только Freight Manager получает `click-control`; остальные click_intercept не проходят `params2list()` / `list2params()`.
