# P2-005 — Юнит-тест ожидает устаревший срок экспресс-перевозки

- ID: P2-005-stale-passenger-express-deadline-test
- Приоритет: P2 (Major, дефект регрессионного теста)
- Статус: подтверждено статически; тест не запускался.
- Категория: юнит-тесты.
- SHA: `2d510811a3244c812fb6eeadf28e9964018d1f54`

## Код и первопричина
[overmap_freight.dm:130–131](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/modules/unit_tests/overmap_freight.dm#L130-L131) создаёт экспресс-пассажирский контракт и проверяет 10 MINUTES. [contract.dm:1–4](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/contract.dm#L1-L4) выбирает пассажирскую длительность, [82–89](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/contract.dm#L82-L89) устанавливает deadline. [defines.dm:146–148](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/defines.dm#L146-L148) устанавливает 20 минут для пассажирского экспресса; это соответствует [changelog:11](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/html/changelogs/bandastation/AutoChangeLog-pr-0.yml#L11).

## Воспроизведение
Запустить freight_passenger/Run после устранения проблем компиляции; после создания reviewed сравнить deadline - world.time.

**Ожидаемое:** 20 MINUTES для пассажирского экспресса.

**Фактическое по коду:** Тест требует 10 MINUTES; ожидаем провал assertion при корректной игровой логике.

## Последствия
Ложный отрицательный результат теста; последующие проверки сценария могут не отработать.

## Исправление и регрессионные тесты
Обновить ожидаемое значение на 20 минут. Отдельно проверять все четыре варианта длительности (груз, пассажир; обычный, экспресс).
