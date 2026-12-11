# P2-006 — Юнит-тест требует уничтожения защищённого контрактного груза

- ID: P2-006-stale-export-deletion-test
- Приоритет: P2 (Major, дефект регрессионного теста)
- Статус: подтверждено статически; тест не запускался.
- Категория: юнит-тесты.
- SHA: `2d510811a3244c812fb6eeadf28e9964018d1f54`

## Код и первопричина
[overmap_freight.dm:270–280](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/modules/unit_tests/overmap_freight.dm#L270-L280) выполняет экспорт ящика и ожидает failed. [exports.dm:57–66](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/modules/cargo/exports.dm#L57-L66) не добавляет в список удаления EXPORT_SOLD_DONT_DELETE. [exports.dm:84–88](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/modules/cargo/exports.dm#L84-L88) возвращает этот результат для контрактного груза. [payloads.dm](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/payloads.dm) определяет защиту типов freight.

## Воспроизведение
Запустить freight_export_damage/Run; создать неповреждённый ящик на борту, вызвать export_item_and_contents с delete_unsold=TRUE, проверить состояние и существование ящика.

**Ожидаемое:** Защищённый ящик сохраняется, выплата за экспорт отсутствует, активный контракт не провален.

**Фактическое по коду:** Тест ожидает failed, хотя удаление именно контрактного ящика исключено; штатный сигнал удаления не должен возникнуть.

## Последствия
Ложный отрицательный результат и риск закрепить ошибочное требование удалять защищённый груз.

## Исправление и регрессионные тесты
Проверять сохранение объекта, отсутствие выплаты и active. Отдельно вызвать qdel ящика и проверить failed; отдельно проверить защиту вложенного груза и одиночный экспорт.
