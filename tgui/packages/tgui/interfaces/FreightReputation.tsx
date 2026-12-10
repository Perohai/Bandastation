import { Box, Section, Stack } from 'tgui-core/components';
import { useBackend } from '../backend';
import { Window } from '../layouts';

type CorporationStanding = {
  name: string;
  value: number;
  tier: string;
  completed: number;
  failed: number;
  last_delta?: number;
  last_reason?: string;
};

type Data = {
  outpost: string | null;
  reputation: CorporationStanding[];
};

export const FreightReputation = () => {
  const { data } = useBackend<Data>();
  const { reputation = [] } = data;

  return (
    <Window width={500} height={600} title="Репутация корабля">
      <Window.Content scrollable>
        <Section title="Корпоративные отношения">
          <Box color="label">
            Репутация принадлежит кораблю, а не отдельному члену экипажа.
            Успешная доставка даёт +10, провал контракта —15.
          </Box>
          {reputation.map((standing) => (
            <Section key={standing.name} level={2} title={standing.name}>
              <Stack align="center">
                <Stack.Item grow>
                  <Box color={standing.value >= 60 ? 'good' : standing.value < 40 ? 'bad' : 'label'}>
                    {standing.tier}
                  </Box>
                </Stack.Item>
                <Stack.Item>
                  <Box bold>{standing.value}/100</Box>
                </Stack.Item>
              </Stack>
              <Box
                background="surface-tertiary"
                height="8px"
                radius="full"
                mt={1}
              >
                <Box
                  background={standing.value >= 60 ? 'green' : standing.value < 40 ? 'red' : 'grey'}
                  width={`${standing.value}%`}
                  height="8px"
                  radius="full"
                />
              </Box>
              <Stack mt={1}>
                <Stack.Item grow>
                  <Box color="good">Успешно: {standing.completed}</Box>
                </Stack.Item>
                <Stack.Item>
                  <Box color="bad">Провалено: {standing.failed}</Box>
                </Stack.Item>
              </Stack>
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
