# P2-021 — Снятие накладной обходит последствия подмены

Приоритет: P2. SHA: `5a45b9adccbc813585a926805ff8d860c81b9b12`. Статическое ревью, без запуска тестов.

## Код
- [payloads.dm:150-154, 323-324, 385-390](https://github.com/Perohai/Bandastation/blob/5a45b9adccbc813585a926805ff8d860c81b9b12/modular_bandastation/overmap/code/trade/freight/payloads.dm)
- [contract.dm:325-340](https://github.com/Perohai/Bandastation/blob/5a45b9adccbc813585a926805ff8d860c81b9b12/modular_bandastation/overmap/code/trade/freight/contract.dm)
- [delivery.dm:242-247](https://github.com/Perohai/Bandastation/blob/5a45b9adccbc813585a926805ff8d860c81b9b12/modular_bandastation/overmap/code/trade/freight/delivery.dm)

## Сценарий и последствия
Снять поддельную бумагу обычным кликом и сдать груз без какой-либо накладной. freight_invoice_penalty_due() требует наличие прикреплённой подделки, проверка unexpected_contents допускает пустой груз. Выплата полная, подмена считается обнаруженной без действия сверки. Отсутствующий оригинал также не мешает сдаче. Игрок может игнорировать документы.

## Рекомендация
Явно определить исход отсутствия бумаги: оформляемое исключение/небольшой штраф или восстановление оригинала, с понятным сообщением. Разделить состояния missing, corrected, detected и substituted.
