# P2-026 — Финансовый интерфейс скрывает задолженность и фактическое списание

Приоритет: P2. Проверенный SHA: `9d7d8c2282e7ff69f5b62a41cbf2567bd7d79434`.

## Доказательство
- [finance.dm:108–123, 179–190](https://github.com/Perohai/Bandastation/blob/9d7d8c2282e7ff69f5b62a41cbf2567bd7d79434/modular_bandastation/overmap/code/trade/freight/finance.dm#L108-L123): сервер передаёт amount, posted_amount, debt_change, debt, contract_id, id, balance; финансовая страница получает долг отдельно.
- [NtosFreightManager.tsx:167–170, 545–549, 580–586](https://github.com/Perohai/Bandastation/blob/9d7d8c2282e7ff69f5b62a41cbf2567bd7d79434/tgui/packages/tgui/interfaces/NtosFreightManager.tsx#L545-L586): тип и рендер страницы используют только balance/history и entry.amount; нет отображения debt, posted_amount, debt_change и debt_collected.
- manager.dm:280–282: overview также передаёт только баланс и пустую историю.

## Сценарий
Тариф 800, после премий осталось 0, оценка 1/5 создаёт корректировку −320 и долг 320. PDA показывает −320 при прежнем нулевом балансе, но не показывает долг. Следующая выплата 500 отображается как +500 при балансе 180; игрок не может понять, куда делось 320.

## Исправление
Показывать долг, номинальную сумму, фактически зачисленную/списанную сумму, погашение долга и тип операции. Не менять экономические коэффициенты.

Статус: подтверждено чтением кода; игра не запускалась.
