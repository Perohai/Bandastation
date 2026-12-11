# Реестр проблем Traders Quests

Проверяемый SHA: `2d510811a3244c812fb6eeadf28e9964018d1f54`.
База: `e4a26bda46191e37431c39600d2c67d7a8db605f` (SpaceStation220/Primera:codex/space-overmap).

| ID | Приоритет | Статус | Проблема |
|---|---|---|---|
| [P0-001](findings/P0-001-freight-dme-includes.md) | P0 | Статически подтверждено для прямой сборки DME; генератор не проверен | Отсутствуют freight include |
| [P2-002](findings/P2-002-passenger-profile-test-shape.md) | P2 | Подтверждено статически | Тест профиля пассажира индексирует отсутствующий ключ |
| [P1-003](findings/P1-003-bonus-foreign-id-account.md) | P1 | Статически подтверждено для заданного состояния | Чужая ID-карта подменяет личный счёт получателя премии |
| [P2-004](findings/P2-004-pda-intercepts-world-clicks.md) | P2 | Подтверждено статически | КПК перехватывает обычные клики; отсутствует helper, вызываемый тестом |
| [P2-005](findings/P2-005-stale-passenger-express-deadline-test.md) | P2 | Подтверждено статически | Юнит-тест ожидает устаревший срок экспресс-перевозки |
| [P2-006](findings/P2-006-stale-export-deletion-test.md) | P2 | Подтверждено статически | Юнит-тест требует уничтожения защищённого контрактного груза |
| [P1-007](findings/P1-007-passenger-inherits-previous-mind.md) | P1 | Подтверждено статически для старого mind с антагонистом | Пассажир наследует старый mind и антагониста |
| [P3-008](findings/P3-008-misleading-permission-denial.md) | P3 | Подтверждено статически | Интерфейс неверно объясняет блокировку заказа наблюдателю |
| [P4-009](findings/P4-009-unconditional-pda-refresh.md) | P4 | Предложение; нагрузка не измерена | Фоновые пересчёты камеры и всех страниц КПК |
