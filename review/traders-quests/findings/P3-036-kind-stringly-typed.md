# P3-036 — Тип контракта как строковые литералы в 80 местах без реестра видов

- **ID:** P3-036
- **Приоритет:** P3
- **Категория:** Architecture / Extensibility / Maintainability
- **Статус:** подтверждено статическим анализом
- **Проверяемый SHA:** `080ba8b7d364b1d42a26f085695f6efac5cbcd91`
- **База:** `e4a26bda46191e37431c39600d2c67d7a8db605f` (`SpaceStation220/Primera:codex/space-overmap`)

## Проблема

Вид контракта (`crate` / `heavy` / `passenger`) не имеет ни defines, ни реестра определений: это голые строки в 80 местах одиннадцати DM-файлов и ключи словарей в двух TSX. Свойства вида размазаны: награда — switch в offers, длительности — proc в contract, режим спавна выводится из `kind != "heavy"` в acceptance, ветки создания payload — switch в commit, веса инцидентов завязаны на `kind == "crate"`, метки UI продублированы в обоих интерфейсах.

## Код

Подсчёт литералов `"crate"|"heavy"|"passenger"` по текущему HEAD: offers 16, acceptance 13, console 12, contract 12, manager 6, payloads 5, delivery/finance/incidents по 4, ship 3, cameras 1 — итого 80.

- [offers.dm:76](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/offers.dm#L76) — список видов при генерации доски захардкожен в цикле.
- [offers.dm:221–234](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/offers.dm#L221-L234) — награды и express-множитель switch'ем по строке.
- [contract.dm:1–4](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/contract.dm#L1-L4) — длительности по виду отдельным proc.
- [acceptance.dm:129](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/acceptance.dm#L129) — `manual = offer["kind"] != "heavy"`: режим доставки выводится из имени вида в точке принятия.
- [acceptance.dm:26–38](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/acceptance.dm#L26-L38) — switch создания payload по виду.
- [incidents.dm:82–98](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/modular_bandastation/overmap/code/trade/freight/incidents.dm#L82-L98) — веса событий завязаны на `kind == "crate"` и исключение пассажира.
- [FreightContracts.tsx:68](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/tgui/packages/tgui/interfaces/FreightContracts.tsx#L68) и [NtosFreightManager.tsx:184](https://github.com/Perohai/Bandastation/blob/080ba8b7d364b1d42a26f085695f6efac5cbcd91/tgui/packages/tgui/interfaces/NtosFreightManager.tsx#L184) — одинаковые словари меток видов в обоих UI; неизвестный вид отображается как `undefined`.

## Последствия

- Добавление четвёртого вида требует синхронных правок минимум в шести DM-файлах и двух TSX, включая неочевидные места (режим спавна из сравнения со строкой, веса инцидентов, QM-ограничение «только пассажир» сравнением с литералом).
- Опечатка в строке вида не ловится компилятором: switch молча уйдёт в default/else ветку.
- Свойства вида нельзя сверить в одном месте при ревью (награда в одном файле, срок в другом, режим доставки — сравнением в третьем).

## Причина

Виды возникли как три строки в списке доски одного файла и росли плоскими сравнениями; defines для статусов контракта при этом введены (`FREIGHT_CONTRACT_*` в defines.dm), а для видов — нет.

## Альтернативная реализация

**Текущая реализация:** строковые литералы и разбросанные switch по виду.

**Альтернатива (по возрастанию инвестиции):**

1. Минимум: defines `FREIGHT_KIND_CRATE/HEAVY/PASSENGER` + единый реестр свойств вида ассоциативным списком (награда, длительности, ручной ли спавн, тип payload) в одном файле; switch'и остаются, но опечатки ловятся поиском по define.
2. Полная: datum-тип вида (`/datum/freight_kind` с сабтайпами) как в паттернах tg-профилей: доска, награда, спавн и UI-метка берутся из определения вида; UI получает метку готовую с сервера вместо словаря.

**Ожидаемый эффект:** добавление вида — один сабтип/строка реестра и ветка спавна; свойства вида проверяются в одном месте.

**Компромиссы:** вариант 2 — рефактор всех точек ветвления с риском регрессий ради гипотетического четвёртого вида; вариант 1 дешевле и закрывает опечатки.

**Приоритет:** низкий до появления нового вида; вариант 1 можно делать попутно при следующей правке видов.

## Проверка

Подтверждены статически: подсчёт литералов, точки switch/сравнений и дубли словарей меток в TSX. Сборка и тесты не запускались.
