import { Box, ProgressBar, Section, Stack } from 'tgui-core/components';
import { useBackend } from '../backend';
import { Window } from '../layouts';

type CorporationStanding = {
  name: string;
  value: number;
  tier: string;
  completed: number;
  failed: number;
  passenger?: boolean;
  neutralized?: number;
  last_delta?: number;
  last_reason?: string;
};

type Data = {
  reputation: CorporationStanding[];
};

export const FreightReputation = () => {
  const { data } = useBackend<Data>();
  const { reputation = [] } = data;

  return (
    <Window width={500} height={600} title="Репутация корабля">
      <Window.Content scrollable>
        <Section title="Репутация перевозчика">
          <Box color="label">
            Заказчики оценивают работу всего экипажа.
            Постоянным перевозчикам предлагают больше заказов. Отзывы пассажиров учитываются отдельно.
          </Box>
          {reputation.map((standing) => (
            <Section key={standing.name} title={standing.name}>
              <Stack align="center">
                <Stack.Item grow>
                  <Box color={standing.value >= 60 ? 'good' : standing.value < 40 ? 'bad' : 'label'}>
                    {standing.tier}
                  </Box>
                </Stack.Item>
                <Stack.Item>
                  <Box>{standing.value}/100</Box>
                </Stack.Item>
              </Stack>
              <ProgressBar value={standing.value} maxValue={100}>
                {standing.value}/100
              </ProgressBar>
              <Stack mt={1}>
                <Stack.Item grow>
                  <Box color="good">Успешно: {standing.completed}</Box>
                </Stack.Item>
                <Stack.Item>
                  <Box color="bad">Провалено: {standing.failed}</Box>
                </Stack.Item>
              </Stack>
              {standing.passenger && (
                <Box color="label">
                  Закрыто отдельно от обычных поездок · {standing.neutralized || 0}
                </Box>
              )}
              {!!standing.last_reason && (
                <Box color="label">
                  Последнее изменение: {standing.last_delta && standing.last_delta > 0 ? '+' : ''}
                  {standing.last_delta || 0} · {standing.last_reason}
                </Box>
              )}
            </Section>
          ))}
        </Section>
      </Window.Content>
    </Window>
  );
};
