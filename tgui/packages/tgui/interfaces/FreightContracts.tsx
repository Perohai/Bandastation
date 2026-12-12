import { useState } from 'react';
import { Box, Button, NoticeBox, Section, Stack } from 'tgui-core/components';
import {
  FreightBooking,
  FreightDetails,
  FreightReceipt,
  type FreightTerms,
  type Offer,
} from '../bandastation/FreightBooking';
import { useBackend } from '../backend';
import { Window } from '../layouts';

type Contract = FreightTerms & {
  id: string;
  number?: string;
  waybill?: string | null;
  paperwork?: string | null;
  paperworkDone?: boolean;
  paperworkResult?: number;
  settling?: boolean;
  name: string;
  destination: string;
  source: string;
  kind: string;
  kindLabel: string;
  express: boolean;
  seconds: number;
  selected: boolean;
  ready: boolean;
  nearConsole?: boolean;
  status: 'active' | 'failed' | 'completed' | 'neutralized';
  manual?: boolean;
  stage?: string;
  rating: number;
  reputationDelta: number;
  review?: string | null;
  fare: number | null;
  failure_reason?: string;
  incident?: string;
  incidentSeconds: number;
};

type Data = {
  outpost: string | null;
  tile: string | null;
  cameraMode: boolean;
  cameraAvailable: boolean;
  pending: boolean;
  cooldown: number;
  limit: number;
  active_count: number;
  reserved_count: number;
  passenger_cooldown: number;
  offers: Offer[];
  contracts: Contract[];
  canAccept?: boolean;
  canDeliver?: boolean;
  quartermasterRestricted?: boolean;
};


export const FreightContracts = () => {
  const { act, data } = useBackend<Data>();
  const [tab, setTab] = useState<'offers' | 'manifest'>('offers');
  const {
    outpost, tile, cameraMode, cameraAvailable, pending, cooldown, limit, active_count,
    reserved_count, passenger_cooldown, offers, contracts, canAccept, canDeliver,
    quartermasterRestricted,
  } = data;
  const blocked = cooldown > 0 || active_count + reserved_count >= limit;

  return (
    <Window width={560} height={640} title="Транспортные контракты">
      <Window.Content scrollable>
        <>
            <Section title="Пункт приёма">
              <Box>Торговый узел: {outpost || 'Нет стыковки с корпоративным узлом'}</Box>
              <Stack align="center" mt={1}>
                <Stack.Item grow>
                  <Box>Грузовая камера: {cameraMode ? 'открыта' : 'закрыта'}</Box>
                  {cameraMode ? (
                    <Box color="label">
                      Перемещайте камеру клавишами движения. Для выбора клетки используйте Ctrl + ЛКМ.
                      Контейнер занимает выбранную клетку и две соседние к востоку.
                    </Box>
                  ) : (
                    <Box color="label">
                      Подведите пассажира или груз вплотную к терминалу назначения. Для сдачи используйте Alt+ЛКМ по терминалу.
                      Для погрузки контейнера нужна камера.
                    </Box>
                  )}
                </Stack.Item>
                <Stack.Item>
                  <Button
                    icon={cameraMode ? 'arrow-left' : 'camera'}
                    disabled={!cameraMode && !cameraAvailable}
                    onClick={() => act(cameraMode ? 'close_camera' : 'open_camera')}
                  >
                    {cameraMode ? 'Вернуться в меню' : 'Открыть камеру'}
                  </Button>
                </Stack.Item>
              </Stack>
              {cameraMode && <Box mt={1}>Выбранная клетка: {tile || '—'}</Box>}
              {!cameraMode && !cameraAvailable && (
                <NoticeBox>Грузовая камера недоступна. Приём ящиков и пассажиров рядом с терминалом сдачи остаётся доступен.</NoticeBox>
              )}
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
                {quartermasterRestricted && (
                  <NoticeBox>
                    Квартирмейстеру станции доступны только пассажирские перевозки. Обычная торговля не затронута.
                  </NoticeBox>
                )}
                {!outpost && <NoticeBox>Для получения заказов пристыкуйтесь к торговому узлу.</NoticeBox>}
                {!!outpost && !offers.length && (
                  <NoticeBox>Нет доступных предложений. Доска каждой корпорации обновляется раз в пять минут. Репутация определяет число доступных заказов.</NoticeBox>
                )}
                {offers.map((offer) => (
                  <Stack key={offer.id} align="center" mb={1}>
                    <Stack.Item grow>
                      <Box>{offer.destination}</Box>
                      <FreightDetails offer={offer} />
                      {!canAccept ? (
                        <Box color="bad">Нет разрешения на принятие заказов. Обратитесь к капитану.</Box>
                      ) : !offer.ready && offer.kind === 'heavy' && !cameraMode ? (
                        <Box color="bad">Откройте камеру. Для контейнера нужны три свободные клетки в ряд.</Box>
                      ) : !offer.ready ? (
                        <Box color="bad">{offer.kind === 'heavy'
                          ? 'Освободите выбранную клетку и две к востоку.'
                          : offer.kind === 'passenger'
                            ? 'Проверьте статус посадки, свободное место и атмосферу у терминала.'
                            : 'Освободите место рядом с терминалом узла.'}</Box>
                      ) : null}
                    </Stack.Item>
                    <Stack.Item>
                      <FreightBooking
                        offer={offer}
                        disabled={!canAccept || blocked || !offer.ready || (offer.kind === 'heavy' && (!cameraMode || !tile)) || (offer.kind === 'passenger' && (!!pending || passenger_cooldown > 0))}
                        accept={() => act('accept', { id: offer.id, tile })}
                      />
                    </Stack.Item>
                  </Stack>
                ))}
              </Section>
            ) : (
              <Section title="Контракты корабля">
                {!contracts.length && <NoticeBox>История перевозок пуста.</NoticeBox>}
                {contracts.map((contract) => (
                  <Section key={contract.id} title={(contract.express ? 'Срочно · ' : '') + (contract.name || 'Транспортный контракт')}>
                    <Box>{contract.source} → {contract.destination}</Box>
                    <Box color="label">
                      Контракт №{contract.number || '—'}{contract.waybill && ` · Накладная ${contract.waybill}`}
                    </Box>
                    {contract.paperwork && (
                      <Box color="label">
                        Оформление: {contract.paperwork} · {contract.paperworkDone
                          ? (contract.paperworkResult === 1 ? 'выполнено (+5%)' : 'ошибка (−5%)')
                          : 'необязательно, Alt+ЛКМ по грузу'}
                      </Box>
                    )}
                    {contract.status === 'active' && contract.settling && (
                      <NoticeBox>Сдача выполняется. Для пассажира может ожидаться подтверждение.</NoticeBox>
                    )}
                    <FreightReceipt contract={contract} />
                    <Box color="label">
                      {contract.kindLabel}
                      {contract.status === 'active' && (
                        <> · Осталось {Math.floor(contract.seconds / 60)} мин {contract.seconds % 60} с</>
                      )}
                    </Box>
                    {contract.kind === 'passenger' && (contract.status === 'active' || contract.status === 'completed') && (
                      <Box color="label">
                        {contract.status === 'completed'
                          ? `Оценка: ${contract.rating ? `${contract.rating}/5` : 'без оценки'} · Тариф ${contract.fare} кр.`
                          : 'Оценка появится после успешной высадки. Она влияет на итоговую выплату и репутацию.'}
                      </Box>
                    )}
                    {contract.status !== 'active' && (
                      <Box color={contract.reputationDelta < 0 ? 'bad' : contract.reputationDelta > 0 ? 'good' : 'label'}>
                        Репутация: {contract.reputationDelta > 0 ? '+' : ''}{contract.reputationDelta}
                      </Box>
                    )}
                    {contract.review && (
                      <Box color="label">Отзыв: {contract.review}</Box>
                    )}
                    {contract.incident && (
                      <NoticeBox danger={contract.incidentSeconds > 0}>
                        {contract.incidentSeconds > 0 && `${contract.incidentSeconds} с · `}
                        {contract.incident}
                      </NoticeBox>
                    )}
                    {contract.status === 'neutralized' ? (
                      <Box color="good">
                        {contract.rewardPaid
                          ? (contract.detentionBonus || 0) > 0
                            ? `Опасный пассажир задержан. Тариф: ${contract.reward} кр. + премия за задержание: ${contract.detentionBonus} кр. (50% тарифа).`
                            : `Поездка закрыта без оценки. ${contract.failure_reason || 'Поездка закрыта без согласия'}. Выплачено ${contract.reward} кр..`
                          : `Перевозка прекращена. ${contract.failure_reason || 'Контракт закрыт'}. Без выплаты.`}
                      </Box>
                    ) : contract.status === 'failed' ? (
                      <Box color="bad">Провален: {contract.failure_reason || 'Нарушены условия перевозки'}</Box>
                    ) : contract.status === 'completed' ? (
                      <Box color="good">Доставлен. Расчёт завершён.</Box>
                    ) : contract.nearConsole ? (
                      <>
                        <Box color="good">
                          {contract.manual
                            ? (contract.kind === 'passenger' ? 'Пассажир у терминала сдачи' : 'Груз у терминала сдачи')
                            : (contract.kind === 'passenger' ? 'Пассажир рядом с консолью' : 'Груз рядом с консолью')}
                        </Box>
                        {!canDeliver && <Box color="bad">Нет разрешения на сдачу контрактов. Обратитесь к капитану.</Box>}
                        {canDeliver && !contract.ready && !contract.settling && (
                          <Box color="average">Сдача пока недоступна: проверьте узел назначения, состояние груза или пассажира и наличие активного инцидента.</Box>
                        )}
                        <Button
                          mt={1}
                          icon="check"
                          disabled={!canDeliver || !contract.ready || contract.settling}
                          onClick={() => act('deliver_nearby', { id: contract.id })}
                        >
                          {contract.kind === 'passenger' ? 'Высадить пассажира' : 'Сдать груз'}
                        </Button>
                      </>
                    ) : contract.manual ? (
                      <NoticeBox>
                        {!canDeliver ? 'Нет разрешения на сдачу контрактов. Обратитесь к капитану.' : contract.stage || 'Переместите груз к консоли приёма на узле назначения.'}
                      </NoticeBox>
                    ) : cameraMode ? (
                      <>
                        <Box color={contract.selected ? 'good' : 'label'}>
                          {contract.selected ? 'Груз выбран камерой' : 'Наведите камеру на груз'}
                        </Box>
                        {!canDeliver && <Box color="bad">Нет разрешения на сдачу контрактов. Обратитесь к капитану.</Box>}
                        <Button
                          mt={1}
                          icon="check"
                          disabled={!canDeliver || !contract.ready || !tile}
                          onClick={() => act('deliver', { id: contract.id, tile })}
                        >
                          {contract.kind === 'passenger' ? 'Высадить пассажира' : 'Сдать груз'}
                        </Button>
                      </>
                    ) : (
                      <NoticeBox>
                        Груз находится на борту. Откройте камеру, чтобы выбрать его для сдачи.
                      </NoticeBox>
                    )}
                  </Section>
                ))}
              </Section>
            )}
        </>
      </Window.Content>
    </Window>
  );
};
