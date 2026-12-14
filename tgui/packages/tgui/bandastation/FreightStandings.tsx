import { Box, Icon, ProgressBar, Section, Stack } from 'tgui-core/components';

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

export function FreightStandings({
  reputation = [],
}: {
  reputation: Standing[];
}) {
  return (
    <Section title="Репутация перевозчика">
      <Box color="label" mb={1}>
        Каждый отправитель оценивает корабль отдельно. Отзывы пассажиров меняют
        только пассажирский рейтинг.
      </Box>
      {reputation.map((standing) => (
        <Section key={standing.name} title={standing.name}>
          <Stack align="center" mb={0.5}>
            <Stack.Item grow>
              <Box
                bold
                color={
                  standing.value >= 60
                    ? 'good'
                    : standing.value < 40
                      ? 'bad'
                      : 'label'
                }
              >
                {standing.tier}
              </Box>
            </Stack.Item>
            {!!standing.slots && (
              <Stack.Item>Мест на доске · {standing.slots}</Stack.Item>
            )}
          </Stack>
          <ProgressBar value={standing.value} maxValue={100}>
            {standing.value}/100
          </ProgressBar>
          {!!standing.benefit && <Box mt={0.5}>{standing.benefit}</Box>}
          {!!standing.charter && (
            <Box color="good">
              <Icon name="award" /> Приоритетная выдача · пополнение за 1 мин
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
          <Box mt={0.5} color="label">
            Успешно {standing.completed} · Провалено {standing.failed}
            {!!standing.passenger &&
              ` · Закрыто отдельно ${standing.neutralized || 0}`}
          </Box>
          {!!standing.last_reason && (
            <Box color="label">
              Последнее изменение: {(standing.last_delta || 0) > 0 ? '+' : ''}
              {standing.last_delta || 0} · {standing.last_reason}
            </Box>
          )}
        </Section>
      ))}
    </Section>
  );
}
