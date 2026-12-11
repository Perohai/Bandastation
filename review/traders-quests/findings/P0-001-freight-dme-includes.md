# P0-001 — Freight-модули отсутствуют в цепочке #include

- Приоритет: P0 (Blocker для сборки непосредственно из версионированного DME).
- Статус: подтверждено статически для сохранённой цепочки DME; автоматическая генерация include при штатной сборке и фактический запуск компилятора не проверены.
- Категория: сборка.
- SHA: `2d510811a3244c812fb6eeadf28e9964018d1f54`.

## Код
- [tgstation.dme:7253](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/tgstation.dme#L7253) подключает modular_bandastation.dme; прямых freight include нет.
- [modular_bandastation.dme:51](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/modular_bandastation.dme#L51) подключает _overmap.dme.
- [_overmap.dme:95–101](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/_overmap.dme#L95-L101) содержит старые торговые модули, но ни одного из 17 новых freight-файлов (проверен весь файл).
- [trade_hub.dm:509–528](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/trade_hub.dm#L509-L528) использует новые типы и глобальные proc.
- [ship.dm:3–29](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/ship.dm#L3-L29) объявляет новые поля корабля.

## Первопричина и воспроизведение
1. Открыть сохранённый tgstation.dme на проверяемом SHA без предварительной регенерации DME.
2. Запустить Dream Maker.
3. Новые типы/процедуры не попадают в единицу компиляции через штатную сохранённую цепочку включений; ссылки в trade_hub и exports останутся неразрешёнными.

Ожидается: все новые DM-файлы включены в сборку. Фактически: отсутствуют в сохранённом _overmap.dme. Конкретный лог компилятора не получен. Если штатный сборщик генерирует DME, проверить его результат отдельно; при наличии такой генерации понизить приоритет для штатной сборки.

## Последствия
Невозможность прямой сборки из сохранённого DME; риск отсутствия всей функциональности.

## Исправление и регрессия
Подключить 17 файлов freight после определения макросов либо явно документировать и проверять обязательную генерацию include. Запустить обычную сборку и UNIT_TESTS/SPACEMAN_DMM с чистого checkout, проверить наличие всех новых типов. Не смешивать с ранее исправленным использованием FREIGHT_* в тестах.
