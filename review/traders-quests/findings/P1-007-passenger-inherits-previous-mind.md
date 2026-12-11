# P1-007 — Новая пассажирская роль наследует mind и антагониста предыдущего персонажа
- ID: P1-007
- Приоритет: P1 (Critical)
- Статус: подтверждено статически при наличии у наблюдателя старого mind с антагонистом; игровой сценарий не запущен.
- Категория: пассажиры, права, жизненный цикл, интеграция с ghost roles.
- SHA: `2d510811a3244c812fb6eeadf28e9964018d1f54`

## Код и первопричина
- [acceptance.dm:173–190](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/acceptance.dm#L173-L190) выбирает наблюдателей по клиенту и ключу, не требует отсутствия старого mind; скрытая роль определяется отдельным броском.
- [acceptance.dm:51–76](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/acceptance.dm#L51-L76) вместо создания нового mind вызывает possessor_mind.transfer_to при совпадении ключа и изменяет assigned_role/name.
- [observer.dm:105–112](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/modules/mob/dead/observer/observer.dm#L105-L112), [349–355](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/modules/mob/dead/observer/observer.dm#L349-L355) сохраняет mind старого тела при обычном ghostize с возможностью возвращения.
- [polling.dm:208–235](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/controllers/subsystem/polling.dm#L208-L235), [286–300](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/controllers/subsystem/polling.dm#L286-L300) не исключает наблюдателей с таким mind/антагонистом.
- [_mind.dm:175–180](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/datums/mind/_mind.dm#L175-L180), [207–227](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/datums/mind/_mind.dm#L207-L227) переносит тот же mind и явно вызывает on_body_transfer для каждого существующего antag_datum.
- [_mind.dm:496–507](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/code/datums/mind/_mind.dm#L496-L507) set_assigned_role не удаляет antag_datums.
- [passengers.dm:74–115](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/passengers.dm#L74-L115) только добавляет новую роль агента при удачном броске, не очищает старые.
- [access.dm:3–8,54–66](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/trade/freight/access.dm#L3-L8) membership использует away_mission_ship/away_crew, а права логиста привязаны к mind; [away_missions.dm:343–375](https://github.com/Perohai/Bandastation/blob/2d510811a3244c812fb6eeadf28e9964018d1f54/modular_bandastation/overmap/code/missions/away_missions.dm#L343-L375) хранит обе стороны назначения. Сохранение прежних прав при смене роли — дополнительный риск; возможные внешние обработчики сигнала смены роли отдельно не проверены.

## Воспроизведение
1. Игрок с активным antag_datum становится наблюдателем через ghostize(TRUE), не отказывается от связи со старым mind, проходит штатные проверки ghost-role.
2. Принимает предложение пассажира, в том числе обычного, без броска на роль агента.
3. После выдачи тела проверить список antag_datums и эффекты on_body_transfer, старые цели и принадлежность новой роли.
4. Дополнительный сценарий: прежний логист того же корабля с выданными ACCEPT/DELIVER становится пассажиром и пробует открыть КПК после посадки.

Ожидается: независимый пассажир с новой игровой идентичностью и только назначенными для этого рейса антагонистическими целями. Старая роль и её полномочия не переходят автоматически.
Фактическое по коду: сохранённый mind переносится в новое тело, все его существующие антагонисты получают on_body_transfer до изменения должности; при обычном билете они не удаляются. Старое тело лишается mind.

## Последствия
Перенос прежних антагонистических эффектов/целей в роль пассажира независимо от риска рейса; потенциальное нарушение изоляции прав и прежнего экипажного назначения. Конкретные эффекты зависят от класса старого антагониста.

## Исправление и регрессия
Использовать штатный путь выдачи новой ghost-role идентичности с новым mind, не переносить прошлые цели и crew assignment, сохранить корректную передачу key и защиту от двойного владения телом. Тест: наблюдатель с mind старого антагониста и отдельным экипажным доступом, без mind, обычный пассажир и агент, повторное принятие, выход из роли. Проверить отсутствие старых полномочий, корректный ckey и соответствие нового mind пассажиру.
