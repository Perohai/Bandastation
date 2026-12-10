import { useState } from 'react';
import { Box, Button, NoticeBox, Section, Stack } from 'tgui-core/components';
import { FreightBooking } from '../bandastation/FreightBooking';
import { useBackend } from '../backend';
import { Window } from '../layouts';

type Offer = {
  id: string;
  destination: string;
  kind: string;
  reward: number;
  expressReward: number;
  shipment: string;
  ready: boolean;
};

type Contract = {
  id: string;
  name: string;
  destination: string;
  source: string;
  kind: string;
  reward: number;
  express: boolean;
  seconds: number;
  selected: boolean;
  ready: boolean;
  status: 'active' | 'failed' | 'completed';
  rating: number;
  fare: number | null;
  failure_reason?: string;
  incident?: string;
  incidentSeconds: number;
};

type Data = {
  outpost: string | null;
  tile: string | null;
  pending: boolean;
  cooldown: number;
  limit: number;
  active_count: number;
  reserved_count: number;
  passenger_cooldown: number;
  offers: Offer[];
  contracts: Contract[];
  accessDenied?: boolean;
  accessReason?: string;
  canAccept?: boolean;
  canDeliver?: boolean;
};

const kindLabels: Record<string, string> = {
  crate: 'Ящик · 1 тайл',
  heavy: 'Контейнер · 3×1 тайла',
  passenger: 'Пассажир · гост-роль',
};

export const FreightContracts = () => {
  const { act, data } = useBackend<Data>();
  const [tab, setTab] = useState<'offers' | 'manifest'>('offers');
  const {
    outpost, tile, pending, cooldown, limit, active_count,
    reserved_count, passenger_cooldown, offers, contracts, accessDenied, accessReason, canAccept, canDeliver,
  } = data;
  const blocked = cooldown > 0 || active_count + reserved_count >= limit;

  return (
    <Window width={560} height={600} title="Транспортные контракты">
      <Window.Content scrollable>
        {accessDenied ? (
          <Section title="Доступ к логистике">
            <NoticeBox danger>{accessReason || 'Нет разрешения VIEW. Обратитесь к капитану корабля.'}</NoticeBox>
          </Section>
        ) : (
          <>
        <Section title="Грузовая камера">
          <Box>Торговый узел: {outpost || 'Нет стыковки с корпоративным узлом'}</Box>
          <Box>Выбранная клетка: {tile || '—'}</Box>
          <Box color="label">
            Перемещайте камеру клавишами движения. Для выбора клетки используйте Ctrl + ЛКМ.
            Контейнер занимает выбранную клетку и две соседние к востоку.
          </Box>
          <Box mt={1}>Активные контракты: {active_count}/{limit} · Резерв: {reserved_count}</Box>
          {!!pending && <NoticeBox>Поиск пассажира. Обычные перевозки остаются доступны.</NoticeBox>}
          {!!passenger_cooldown && <Box color="average">Повторный поиск пассажира через {passenger_cooldown} с</Box>}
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
              <NoticeBox>Нет доступных предложений. Доска каждой корпорации обновляется раз в пять минут. Репутация определяет число доступных заказов.</NoticeBox>
            )}
            {offers.map((offer) => (
              <Stack key={offer.id} align="center" mb={1}>
                <Stack.Item grow>
                  <Box>{offer.destination}</Box>
                  <Box color="label">{kindLabels[offer.kind]} · {offer.shipment}</Box>
                  {!offer.ready && <Box color="bad">Недоступно: проверьте выбранную клетку, резерв и поиск пассажира</Box>}
                </Stack.Item>
                <Stack.Item>
                  <FreightBooking
                    offer={offer}
                    disabled={!canAccept || blocked || !offer.ready || !tile || (offer.kind === 'passenger' && (!!pending || passenger_cooldown > 0))}
                    accept={(express) => act('accept', { id: offer.id, tile, express })}
                  />
                </Stack.Item>
              </Stack>
            ))}
          </Section>
        ) : (
          <Section title="Контракты корабля">
            {!contracts.length && <NoticeBox>История перевозок пуста.</NoticeBox>}
            {contracts.map((contract) => (
              <Section key={contract.id} title={(contract.express ? 'Срочно · ' : '') + (contract.name || 'Транспортный контракт')} level={2}>
                <Box>{contract.source} → {contract.destination}</Box>
                <Box color="label">
                  Награда: {contract.reward} кр.
                  {contract.status === 'active' && (
                    <> · Осталось {Math.floor(contract.seconds / 60)} мин {contract.seconds % 60} с</>
                  )}
                </Box>
                {contract.kind === 'passenger' && (
                  <Box color="label">
                    {contract.status === 'completed'
                      ? `Оценка: ${contract.rating ? contract.rating + '/5' : 'без оценки'} · Тариф ${contract.fare} кр.`
                      : 'Пассажир оценит поездку при высадке. Выплата от 60% до 140% тарифа.'}
                  </Box>
                )}
                {contract.incident && (
                  <NoticeBox danger={contract.incidentSeconds > 0}>
                    {contract.incidentSeconds > 0 && `${contract.incidentSeconds} с · `}
                    {contract.incident}
                  </NoticeBox>
                )}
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
                      disabled={!canDeliver || !contract.ready || !tile}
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
          </>
        )}
      </Window.Content>
    </Window>
  );
};
