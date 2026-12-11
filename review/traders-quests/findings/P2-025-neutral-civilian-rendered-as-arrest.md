# P2-025 — Нейтральная сдача обычного пассажира отображается как задержание

Приоритет: P2. Проверенный SHA: `9d7d8c2282e7ff69f5b62a41cbf2567bd7d79434`.

## Доказательство
- [delivery.dm, settle_unconsented_passenger](https://github.com/Perohai/Bandastation/blob/9d7d8c2282e7ff69f5b62a41cbf2567bd7d79434/modular_bandastation/overmap/code/trade/freight/delivery.dm): выставляет FREIGHT_CONTRACT_NEUTRALIZED, reward_paid = TRUE через pay_freight_contract; detention_bonus_amount остаётся 0.
- [FreightContracts.tsx:222–226](https://github.com/Perohai/Bandastation/blob/9d7d8c2282e7ff69f5b62a41cbf2567bd7d79434/tgui/packages/tgui/interfaces/FreightContracts.tsx#L222-L226): любой neutralized + rewardPaid отображает «Пассажир сдан ... премия за задержание ... (50% тарифа)».
- [NtosFreightManager.tsx:436–440](https://github.com/Perohai/Bandastation/blob/9d7d8c2282e7ff69f5b62a41cbf2567bd7d79434/tgui/packages/tgui/interfaces/NtosFreightManager.tsx#L436-L440): аналогичная ветка без различения причин.

## Сценарий
Доставить обычного пассажира, получить отказ, открыть историю в консоли и PDA. Ожидается нейтральная оплата без ареста; фактически интерфейсы показывают задержание и нулевую премию. Реальная выплата не затронута.

## Исправление
Передавать явный тип нейтрального завершения или различать по detentionBonus/признаку hostile; показывать причину, 100% тарифа, отсутствие изменения репутации и сохранение тела. Не менять бонус за задержание.

Статус: подтверждено чтением кода; игра не запускалась.
