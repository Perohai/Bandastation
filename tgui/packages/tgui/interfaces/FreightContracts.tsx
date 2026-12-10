import { useState } from 'react';
import { Box, Button, NoticeBox, Section, Stack } from 'tgui-core/components';
import { useBackend } from '../backend';
import { Window } from '../layouts';

type Offer = {
  id: string;
  destination: string;
  kind: string;
  reward: number;
  ready: boolean;
};

type Contract = {
  id: string;
  name: string;
  destination: string;
  source: string;
  kind: string;
  reward: number;
  seconds: number;
  selected: boolean;
  ready: boolean;
  status: 'active' | 'failed' | 'completed';
  failure_reason?: string;
};

type Data = {
  outpost: string | null;
  tile: string | null;
  pending: boolean;
  cooldown: number;
  limit: number;
  active_count: number;
  offers: Offer[];
  contracts: Contract[];
};

const kindLabels: Record<string, string> = {
  crate: 'Ящик · 1 тайл',
  heavy: 'Контейнер · 3×1 тайла',
  passenger: 'Пассажир · гост-роль',
};

export const FreightContracts = () => {
  const { act, data } = useBackend<Data>();
  const [tab, setTab] = useState<'offers' | 'manifest'>('offers');
  const { outpost, tile, pending, cooldown, limit, active_count, offers, contracts } = data;
  const blocked = pending || cooldown > 0 || active_count >= limit;

  return (
    <Window width={560} height={600} title="Транспортные контракты">
      <Window.Content scrollable>
        <Section title="Грузовая камера">
          <Box>Торговый узел: {outpost || 'Нет стыковки с корпоративным узлом'}</Box>
          <Box>Выбранная клетка: {tile || '—'}</Box>
          <Box color="label">
            Перемещайте камеру клавишами движения. Для выбора клетки используйте Ctrl + ЛКМ.
            Контейнер занимает выбранную клетку и две соседние к востоку.
          </Box>
          <Box mt={1}>Активные контракты: {active_count}/{limit}</Box>
          {!!pending && <NoticeBox>Ожидание ответа пассажиров...</NoticeBox>}
          {!!cooldown && <Box color="average">Новый заказ через {cooldown} с</Box>}
          <Stack mt={1}>
            <Stack.Item grow>
              <Button fluid selected={tab === 'offers'} onClick={() => setTab('offers')}>
                Предложения ({offers.length})
              </Button>
            </Stack.Item>
            <Stack.Item grow>
              <Button fluid selected={tab === 'manifest'} onClick={() => setTab('manifest')}>
                Манифест ({contracts.length})
              </Button>
            </Stack.Item>
            <Stack.Item>
              <Button icon="chart-line" onClick={() => act('reputation')}>
                Репутация
              </Button>
            </Stack.Item>
          </Stack>
        </Section>

        {tab === 'offers' ? (
          <Section title="Контракты корпорации">
            {!outpost && <NoticeBox>Для получения заказов пристыкуйтесь к торговому узлу.</NoticeBox>}
            {!!outpost && !offers.length && (
              <NoticeBox>Нет доступных предложений. Обновление доски происходит раз в пять минут или при изменении уровня репутации.</NoticeBox>
            )}
            {offers.map((offer) => (
              <Stack key={offer.id} align="center" mb={1}>
                <Stack.Item grow>
                  <Box bold>{offer.destination}</Box>
                  <Box color="label">{kindLabels[offer.kind]} · {offer.reward} кр.</Box>
                  {!offer.ready && <Box color="bad">Выбранная клетка занята или не видна камере</Box>}
                </Stack.Item>
                <Stack.Item>
                  <Button
                    icon="truck-loading"
                    disabled={blocked || !offer.ready || !tile}
                    onClick={() => act('accept', { id: offer.id, tile })}
                  >
                    Принять
                  </Button>
                </Stack.Item>
              </Stack>
            ))}
          </Section>
        ) : (
          <Section title="Контракты корабля">
            {!contracts.length && <NoticeBox>История перевозок пуста.</NoticeBox>}
            {contracts.map((contract) => (
              <Section key={contract.id} title={contract.name || 'Транспортный контракт'} level={2}>
                <Box>{contract.source} → {contract.destination}</Box>
                <Box color="label">
                  Награда: {contract.reward} кр.
                  {contract.status === 'active' && (
                    <> · Осталось {Math.floor(contract.seconds / 60)} мин {contract.seconds % 60} с</>
                  )}
                </Box>
                {contract.status === 'failed' ? (
                  <Box color="bad">Провален: {contract.failure_reason || 'Нарушены условия перевозки'}</Box>
                ) : contract.status === 'completed' ? (
                  <Box color="good">Доставлен. Репутация отправителя повышена.</Box>
                ) : (
                  <>
                    <Box color={contract.selected ? 'good' : 'label'}>
                      {contract.selected ? 'Груз выбран камерой' : 'Наведите камеру на груз'}
                    </Box>
                    <Button
                      mt={1}
                      icon="check"
                      disabled={!contract.ready || !tile}
                      onClick={() => act('deliver', { id: contract.id, tile })}
                    >
                      {contract.kind === 'passenger' ? 'Высадить пассажира' : 'Сдать груз'}
                    </Button>
                  </>
                )}
              </Section>
            ))}
          </Section>
        )}
      </Window.Content>
    </Window>
  );
};
