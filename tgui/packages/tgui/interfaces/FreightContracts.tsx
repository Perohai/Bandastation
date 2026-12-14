import { useState } from 'react';
import { Box, Button, NoticeBox, Section, Stack } from 'tgui-core/components';
import {
  FreightBooking,
  FreightDeadline,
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
  seized?: boolean;
  seconds: number;
  selected: boolean;
  ready: boolean;
  nearConsole?: boolean;
  terminalHandoffPending?: boolean;
  status: 'active' | 'failed' | 'completed' | 'neutralized';
  manual?: boolean;
  stage?: string;
  rating: number;
  reputationDelta: number;
  review?: string | null;
  fare: number | null;
  failure_reason?: string;
  lateDelivery?: boolean;
  lateEligible?: boolean;
  latePaid?: number;
  incident?: string;
  incidentSeconds: number;
};

type Data = {
  boarding?: string;
  generation?: number;
  capacity?: boolean;
  items?: Array<{
    id: string;
    number: string;
    kind: string;
    name: string;
    price: number;
    ready: boolean;
  }>;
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
  carrier?: boolean;
};


export const FreightContracts = () => {
  const { act, data } = useBackend<Data>();
  const [selectedTab, setTab] = useState<'offers' | 'manifest'>('offers');
  const {
    outpost, tile, cameraMode, cameraAvailable, pending, cooldown, limit, active_count,
    reserved_count, passenger_cooldown, offers, contracts, canAccept, canDeliver,
    carrier,
  } = data;
  const tab = carrier ? selectedTab : 'manifest';
  if (data.boarding) {
    return (
      <Window width={520} height={560} title="Перенаправление груза">
        <Window.Content scrollable>
          <Section title={`Принимающий трюм · ${data.boarding}`}>
            <Box mb={1}>
              Узлы выкупают перенаправленные партии сразу после стыковки за
              40% тарифа. Перенос аннулирует прежнюю накладную.
              В списке только грузы на борту без аварий и постороннего содержимого.
            </Box>
            {!!cameraMode && (
              <Box mb={1}>
                Выберите свободное место в своём трюме клавишами движения или
                Ctrl + ЛКМ. Контейнер занимает ещё две клетки справа.
              </Box>
            )}
            <Button
              icon="camera"
              disabled={!cameraAvailable}
              onClick={() => act(cameraMode ? 'close_camera' : 'open_camera')}
            >
              {cameraMode ? 'Отключиться' : 'Открыть камеру своего трюма'}
            </Button>
            {tile && <Box>Место приёма · {tile}</Box>}
          </Section>
          {!cameraAvailable && <NoticeBox>Нет связи с грузовой камерой.</NoticeBox>}
          {!data.capacity && <NoticeBox>Нет свободных мест в манифесте.</NoticeBox>}
          {!data.items?.length && <NoticeBox>Нет доступных партий на борту.</NoticeBox>}
          {data.items?.map((item) => (
            <Section key={item.id} title={item.name}>
              <Box mb={1}>
                {item.number} · {item.kind === 'heavy' ? 'Контейнер 3×1' : 'Ящик 1×1'} · Выкуп {item.price} кр.
              </Box>
              <Button.Confirm
                disabled={!item.ready}
                confirmContent="Подтвердить перенос?"
                onClick={() => act('redirect', { id: item.id, tile, generation: data.generation })}
              >
                {cameraMode && !item.ready && data.capacity ? 'Выберите свободное место' : 'Перенаправить'}
              </Button.Confirm>
            </Section>
          ))}
        </Window.Content>
      </Window>
    );
  }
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
              {!!cameraMode && <Box mt={1}>Выбранная клетка: {tile || '—'}</Box>}
              {!cameraMode && !cameraAvailable && (
                <NoticeBox>
                  Грузовая камера недоступна.
                  {!!carrier && ' Приём ящиков и пассажиров рядом с терминалом сдачи остаётся доступен.'}
                </NoticeBox>
              )}
              <Box mt={1}>Активные контракты: {active_count}/{limit} · Резерв: {reserved_count}</Box>
              {!!pending && <NoticeBox>Поиск пассажира. Обычные перевозки остаются доступны.</NoticeBox>}
              {!!passenger_cooldown && <Box color="average">Повторный поиск пассажира через {passenger_cooldown} с</Box>}
              {!!cooldown && <Box color="average">Новый заказ через {cooldown} с</Box>}
              <Stack mt={1}>
                {!!carrier && (
                  <Stack.Item grow>
                    <Button fluid selected={tab === 'offers'} onClick={() => setTab('offers')}>
                      Предложения ({offers.length})
                    </Button>
                  </Stack.Item>
                )}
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
              <Section title="Предложения корпорации">
                {!outpost && <NoticeBox>Для получения заказов пристыкуйтесь к торговому узлу.</NoticeBox>}
                {!!outpost && !offers.length && (
                  <NoticeBox>Нет доступных предложений. Доска каждой корпорации обновляется раз в пять минут. Репутация определяет число доступных заказов.</NoticeBox>
                )}
                {offers.map((offer) => (
                  <Section key={offer.id} title={offer.destination}>
                    <Stack align="center">
                      <Stack.Item grow>
                        <Box bold color="good">Новый заказ</Box>
                        <FreightDetails offer={offer} />
                        {!canAccept ? (
                          <Box color="bad">Нет разрешения на принятие заказов. Обратитесь к капитану.</Box>
                        ) : !offer.ready && offer.kind === 'heavy' && !cameraMode ? (
                          <Box color="bad">Откройте камеру. Для контейнера нужны три свободные клетки в ряд.</Box>
                        ) : !offer.ready ? (
                          <Box color="bad">{offer.kind === 'heavy'
                            ? offer.placementIssue || 'Освободите выбранную клетку и две к востоку.'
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
                  </Section>
                ))}
              </Section>
            ) : (
              <Section title="Манифест корабля">
                {!contracts.length && <NoticeBox>История перевозок пуста.</NoticeBox>}
                {contracts.map((contract) => (
                  <Section key={contract.id} title={(contract.express ? 'Срочно · ' : '') + (contract.name || 'Транспортный контракт')}>
                    <Box bold>{contract.source} → {contract.destination}</Box>
                    {!contract.seized && contract.status === 'active' && (
                      <FreightDeadline seconds={contract.seconds} />
                    )}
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
                    {contract.status === 'active' && !!contract.settling && (
                      <NoticeBox>Сдача выполняется. Для пассажира может ожидаться подтверждение.</NoticeBox>
                    )}
                    {contract.status === 'active' && !contract.settling && !!contract.stage && (
                      <Box bold mb={1}>{contract.stage}</Box>
                    )}
                    {contract.lateDelivery ? (
                      <Box color="average">Остаток выплаты: {contract.reward} кр. (20% первоначального тарифа {contract.quoted} кр.)</Box>
                    ) : contract.latePaid ? (
                      <Box color="label">Поздняя сдача оплачена: {contract.latePaid} кр.</Box>
                    ) : contract.seized ? <Box>Выкуп партии · 40% тарифа · {contract.reward} кр.</Box> : <FreightReceipt contract={contract} />}
                    <Box color="label">{contract.kindLabel}</Box>
                    {contract.kind === 'passenger' && (contract.status === 'active' || contract.status === 'completed') && (
                      <Box color="label">
                        {contract.status === 'completed'
                          ? (contract.awaitingReview ? 'Отзыв ещё не получен' : `Оценка: ${contract.rating ? `${contract.rating}/5` : 'без оценки'}`)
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
                      <Box color="bad">{contract.lateDelivery ? (contract.lateEligible ? 'Просрочен. Сдайте ящик у терминала первоначального получателя. Штраф репутации уже применён.' : 'Просрочен. Поздняя сдача сейчас недоступна.') : contract.latePaid ? 'Первоначальный контракт провален. Поздняя сдача не восстанавливает репутацию.' : `Провален: ${contract.failure_reason || 'Нарушены условия перевозки'}`}</Box>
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
                        {!!canDeliver && !contract.ready && !contract.settling && (
                          <Box color="average">Сдача пока недоступна: проверьте узел назначения, состояние груза или пассажира и наличие активного инцидента.</Box>
                        )}
                        <Button
                          mt={1}
                          icon="check"
                          disabled={!canDeliver || !contract.ready || contract.settling}
                          onClick={() => act('deliver_nearby', { id: contract.id })}
                        >
                          {contract.seized ? 'Продать груз' : contract.kind === 'passenger' ? 'Начать высадку' : 'Сдать груз'}
                        </Button>
                      </>
                    ) : contract.manual || contract.terminalHandoffPending ? (
                      <NoticeBox>
                        {!canDeliver ? 'Нет разрешения на сдачу контрактов. Обратитесь к капитану.' : 'На узле откройте торговый терминал → Сдать перевозку.'}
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
                          {contract.seized ? 'Продать груз' : contract.kind === 'passenger' ? 'Начать высадку' : 'Сдать груз'}
                        </Button>
                      </>
                    ) : (
                      <NoticeBox>
                        Для сдачи из трюма откройте камеру и выберите груз через Ctrl + ЛКМ.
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
