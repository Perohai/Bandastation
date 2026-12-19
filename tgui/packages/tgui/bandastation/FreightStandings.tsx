import { Box, Icon, Section } from 'tgui-core/components';

export type Standing = {
  name: string;
  value: number;
  tier: string;
  slots?: number;
  nextTier?: number;
  benefit?: string;
  unlock?: string;
  charter?: boolean;
  trapChance?: number;
  completed: number;
  failed: number;
  passenger?: boolean;
  neutralized?: number;
  last_delta?: number;
  last_reason?: string;
};

export type FreightProgression = {
  total: number;
  average: number;
  scales: number;
  maximumTotal: number;
  limit: number;
  base: number;
  maximum: number;
  nextLimit?: number | null;
  nextAverage?: number | null;
  nextTotal?: number | null;
  progress: number;
};

export function FreightStandings({
  reputation = [],
  progress,
}: {
  reputation: Standing[];
  progress?: FreightProgression | null;
}) {
  return (
    <Section title="Репутация перевозчика">
      <Box color="label" mb={1}>
        Каждый отправитель оценивает корабль отдельно. Отзывы пассажиров меняют
        только пассажирский рейтинг. Общая репутация всех направлений открывает
        больше одновременных заказов.
      </Box>
      {!!progress && (
        <Box mb={1}>
          <div className="FreightDispatch">
            <div>
              <div className="FreightMeta">Общая репутация</div>
              <strong>
                {progress.total} / {progress.maximumTotal}
              </strong>
            </div>
            <div>
              <div className="FreightMeta">Средняя оценка</div>
              <strong>{progress.average} / 100</strong>
            </div>
            <div>
              <div className="FreightMeta">Заказов одновременно</div>
              <strong>
                {progress.limit} из {progress.maximum}
              </strong>
            </div>
          </div>
          <Box
            className="FreightStanding__track"
            color={progress.limit >= progress.maximum ? 'good' : 'orange'}
          >
            <div style={{ width: `${progress.progress}%` }} />
          </Box>
          <Box color="label">
            {progress.nextLimit
              ? `До ${progress.nextLimit} заказов сразу: средняя репутация ${progress.nextAverage} (ещё ${Math.max(0, (progress.nextTotal || 0) - progress.total)} очк. общей репутации)`
              : `Достигнут максимум: ${progress.maximum} заказов одновременно.`}
          </Box>
        </Box>
      )}
      {!reputation.length && (
        <Box color="label">Данных об отправителях пока нет.</Box>
      )}
      <div className="FreightGrid">
        {reputation.map((standing) => {
          const color =
            standing.value >= 60
              ? 'good'
              : standing.value < 40
                ? 'bad'
                : 'orange';
          return (
            <article className="FreightStanding" key={standing.name}>
              <div className="FreightRow">
                <Box color={color} fontSize="1.6rem">
                  <Icon name={standing.passenger ? 'users' : 'building'} />
                </Box>
                <div className="FreightStanding__name">
                  {standing.name}
                  <Box color={color} fontSize="0.95rem">
                    {standing.tier}
                  </Box>
                </div>
                <Box color={color} bold fontSize="1.55rem">
                  {standing.value}
                  <Box inline color="label" fontSize="1rem">
                    {' '}
                    / 100
                  </Box>
                </Box>
              </div>
              <Box className="FreightStanding__track" color={color}>
                <div style={{ width: `${standing.value}%` }} />
              </Box>
              <div className="FreightRow">
                <Box color="label">
                  <Icon name="check" color="good" /> Успешно{' '}
                  {standing.completed} · Провалено {standing.failed}
                  {!!standing.passenger &&
                    ` · Закрыто отдельно ${standing.neutralized || 0}`}
                </Box>
                {!!standing.slots && (
                  <Box color="label">Мест на доске · {standing.slots}</Box>
                )}
              </div>
              {!!standing.benefit && <Box mt={0.5}>{standing.benefit}</Box>}
              {!!standing.charter && (
                <Box color="good">
                  <Icon name="award" /> Приоритетная выдача · пополнение за 1
                  мин
                </Box>
              )}
              {!!standing.trapChance && (
                <Box color="orange">
                  <Icon name="triangle-exclamation" /> Риск подставы в ящике ·{' '}
                  {standing.trapChance}%
                </Box>
              )}
              {!!standing.nextTier && (
                <Box color="label">
                  Ещё {standing.nextTier - standing.value} очк. до{' '}
                  {standing.nextTier}
                  {standing.unlock && ` · ${standing.unlock}`}
                </Box>
              )}
              {!!standing.last_reason && (
                <Box color="label">
                  Последнее изменение:{' '}
                  {(standing.last_delta || 0) > 0 ? '+' : ''}
                  {standing.last_delta || 0} · {standing.last_reason}
                </Box>
              )}
            </article>
          );
        })}
      </div>
    </Section>
  );
}
