# P4-009 — Фоновые пересчёты камеры и всех страниц КПК
- ID: P4-009-unconditional-pda-refresh
- Приоритет: P4
- Статус: Предложение; нагрузка не измерена
- Категория: Производительность
- SHA: `2d510811a3244c812fb6eeadf28e9964018d1f54`

## Код и первопричина
[manager.dm:63](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/manager.dm#L63) включает always_update_ui. [manager.dm:360–376](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/manager.dm#L360-L376) раз в секунду вызывает bind_camera_session, update_camera_screen, SStgui.update_uis без информации об активной вкладке. [manager.dm:124](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/manager.dm#L124) запрашивает палубы, [cameras.dm:42–65](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/cameras.dm#L42-L65) проходит все машины типа freight_contract. [manager.dm:230–274](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/manager.dm#L230-L274) строит данные всех вкладок, включая доступ и финансы; [access.dm:11–27](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/access.dm#L11-L27) перебирает глобальные списки манифеста. [NtosFreightManager.tsx:181–185](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/tgui/packages/tgui/interfaces/NtosFreightManager.tsx#L181-L185) хранит страницу только на клиенте.

## Сценарий для профилирования
Открыть приложение у нескольких членов экипажей, в том числе на вкладках финансов/репутации без камеры, сравнить время process_tick, ui_data, количество сканирований машин и объём данных при 1/5/10 активных КПК. Ожидается: камера и дорогие данные обновляются только когда используются или инвалидированы. Фактическое по статическому анализу: данные готовятся без учёта вкладки. Не утверждается, что FPS/tick usage уже неприемлемы.

## Последствия
Потенциальное масштабирование затрат с числом активных КПК и машин, дублирующие пересчёты между получателями. Профилирование не проводилось.

## Улучшение и регрессия
Передавать активную страницу с серверной валидацией; разделить лёгкие счётчики, камеру, доступ и историю; кэшировать палубы с инвалидированием. Сохранить проверку свежего состояния непосредственно перед действиями. Сравнить замеры и проверить переключение вкладок, разрушение камеры, изменение прав.
