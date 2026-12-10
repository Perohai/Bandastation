import { useState } from 'react';
import { Box, Button, NoticeBox, Section, Stack } from 'tgui-core/components';
import { useBackend } from '../backend';
import { Window } from '../layouts';

type Offer = {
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
};

type Data = {
  outpost: string | null;
  tile: string | null;
  pending: boolean;
  cooldown: number;
  limit: number;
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
  const { outpost, tile, pending, cooldown, limit, offers, contracts } = data;
  const blocked = pending || cooldown > 0 || contracts.length >= limit;

  return (
    <Window width={540} height={540} title="Транспортные контракты">
      <Window.Content scrollable>
        <Section title="Грузовая камера">
          <Box>Узел: {outpost || 'В полёте / нет связи'}</Box>
          <Box>Клетка под курсором: {tile || '—'}</Box>
          <Box color="label">
            Передвигайте камеру клавишами движения или закройте окно и
            откройте его кнопкой на HUD. Контейнер занимает выбранную и две
            соседние клетки к востоку.
          </Box>
          <Box mt={1}>
            Активные контракты: {contracts.length}/{limit}
          </Box>
          {!!pending && <NoticeBox>Ожидание пассажира...</NoticeBox>}
          {!!cooldown && <Box color="average">Новый заказ через {cooldown} с</Box>}
          <Stack mt={1}>
            <Stack.Item grow>
              <Button fluid selected={tab === 'offers'} onClick={() => setTab('offers')}>
                Предложения
              </Button>
            </Stack.Item>
            <Stack.Item grow>
              <Button fluid selected={tab === 'manifest'} onClick={() => setTab('manifest')}>
                Манифест ({contracts.length})
              </Button>
            </Stack.Item>
          </Stack>
        </Section>
        {tab === 'offers' ? (
          <Section title="Доступные перевозки">
            {!outpost && <NoticeBox>Пристыкуйтесь к торговому узлу.</NoticeBox>}
            {!!outpost && !offers.length && <NoticeBox>Нет доступных маршрутов.</NoticeBox>}
            {offers.map((offer) => (
              <Stack key={offer.destination + ':' + offer.kind} align="center" mb={1}>
                <Stack.Item grow>
                  <Box bold>{offer.destination}</Box>
                  <Box color="label">{kindLabels[offer.kind]} · {offer.reward} кр.</Box>
                  {!offer.ready && <Box color="bad">Нет свободного места</Box>}
                </Stack.Item>
                <Stack.Item>
                  <Button
                    icon="truck-loading"
                    disabled={blocked || !offer.ready || !tile}
                    onClick={() => act('accept', {
                      destination: offer.destination,
                      kind: offer.kind,
                      tile,
                    })}
                  >
                    Принять
                  </Button>
                </Stack.Item>
              </Stack>
            ))}
          </Section>
        ) : (
          <Section title="Активные контракты">
            {!contracts.length && <NoticeBox>Нет активных перевозок.</NoticeBox>}
            {contracts.map((contract) => (
              <Section key={contract.id} title={contract.name} level={2}>
                <Box>{contract.source} → {contract.destination}</Box>
                <Box color="label">
                  Награда: {contract.reward} кр. · Осталось {Math.floor(contract.seconds / 60)} мин {contract.seconds % 60} с
                </Box>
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
              </Section>
            ))}
          </Section>
        )}
      </Window.Content>
    </Window>
  );
};
