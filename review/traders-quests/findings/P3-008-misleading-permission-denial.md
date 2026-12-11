# P3-008 — Интерфейс неверно объясняет блокировку заказа наблюдателю
- ID: P3-008-misleading-permission-denial
- Приоритет: P3
- Статус: Подтверждено статически
- Категория: UX
- SHA: `2d510811a3244c812fb6eeadf28e9964018d1f54`

## Код и первопричина
[access.dm:54–66](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/access.dm#L54-L66) даёт обычному экипажу только VIEW. [manager.dm:222–239](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/manager.dm#L222-L239) включает can_accept в ready; [NtosFreightManager.tsx:325–345](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/tgui/packages/tgui/interfaces/NtosFreightManager.tsx#L325-L345) не проверяет canAccept при объяснении false и сообщает о месте погрузки. [FreightContracts.tsx:118–129](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/tgui/packages/tgui/interfaces/FreightContracts.tsx#L118-L129) блокирует кнопку при !canAccept, но не объясняет отсутствие права, если offer.ready=true.

## Воспроизведение
Открыть КПК обычным членом экипажа с VIEW, без ACCEPT, при стыковке, свободном слоте, истёкшем cooldown и свободной клетке. Посмотреть обычное и тяжёлое предложения; повторить на стационарной консоли.
Ожидается: видимая причина «Нет разрешения на принятие заказов. Обратитесь к капитану».
Фактическое по коду: КПК просит освободить место или выбрать тайл, хотя проблема в праве. Консоль показывает отключённую кнопку без конкретной причины.

## Последствия
Игрок пытается исправить несуществующую проблему погрузки, не понимает способ получить доступ. Серверная авторизация остаётся правильной.

## Исправление и регрессия
При !canAccept отображать причину первой после проверки принадлежности узлу, аналогично !canDeliver для сдачи. Проверить матрицу VIEW/ACCEPT/DELIVER, свободного места, лимита, cooldown и удалённого узла; статический анализ, UI не запускался.
