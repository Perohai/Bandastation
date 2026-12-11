# P1-020 — Накладные Traders Quests участвуют в штатной экономике Cargo

Приоритет: P1. SHA: `5a45b9adccbc813585a926805ff8d860c81b9b12`. Статическое ревью, без запуска тестов.

## Код
- [payloads.dm:197-199, 299-311, 464-472](https://github.com/Perohai/Bandastation/blob/5a45b9adccbc813585a926805ff8d860c81b9b12/modular_bandastation/overmap/code/trade/freight/payloads.dm)
- [code/modules/cargo/order.dm](https://github.com/Perohai/Bandastation/blob/5a45b9adccbc813585a926805ff8d860c81b9b12/code/modules/cargo/order.dm)
- [code/modules/cargo/exports/manifest.dm](https://github.com/Perohai/Bandastation/blob/5a45b9adccbc813585a926805ff8d860c81b9b12/code/modules/cargo/exports/manifest.dm)

## Сценарий и последствия
Создаётся штатный /obj/item/paper/fluff/jobs/cargo/manifest с order_cost=reward и errors=0. Накладная остаётся на полу после доставки; подделка создаёт второй такой же предмет. Штатный экспорт manifest_correct принимает одобренный документ без проверки источника и платит до 12% order_cost. Если бумагу доставить на обычный экспорт Cargo и поставить разрешающий штамп, возможна дополнительная выплата, не связанная с контрактом. Анализ условия экспорта подтверждён; физический маршрут до обычного Cargo не проверялся.

## Рекомендация
Использовать специализированный подтип с явным исключением из всех native manifest exports (или отдельный тип бумаги), сохранив чтение/прикрепление; не полагаться лишь на запрет экспорта ящика.
