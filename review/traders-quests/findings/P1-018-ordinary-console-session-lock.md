# P1-018 — Обычная консоль остаётся занята прежним оператором

Приоритет: P1. SHA: `5a45b9adccbc813585a926805ff8d860c81b9b12`. Статическое ревью, без запуска тестов.

## Код
- [console.dm:123-155, 525-565](https://github.com/Perohai/Bandastation/blob/5a45b9adccbc813585a926805ff8d860c81b9b12/modular_bandastation/overmap/code/trade/freight/console.dm)
- [code/game/machinery/computer/camera_advanced.dm:116-163](https://github.com/Perohai/Bandastation/blob/5a45b9adccbc813585a926805ff8d860c81b9b12/code/game/machinery/computer/camera_advanced.dm)

## Сценарий и последствия
Оператор открывает обычное меню, закрывает его или уходит, оставаясь онлайн. В режиме меню current_user не назначается, а attack_hand проверяет только наличие client у старого freight_session до отказа новому оператору. Отсутствует freight ui_close; валидация base_session_valid старого оператора при захвате не вызывается. Другой экипаж получает «консоль занята».

## Рекомендация
Освобождать меню при закрытии окна, уходе, утрате доступа и logout; перед отказом новому оператору проверять действительность предыдущей сессии. Не ломать режим камеры.
