import { useState } from 'react';
import {
  Box,
  Button,
  LabeledList,
  NoticeBox,
  Section,
  Stack,
} from 'tgui-core/components';
import {
  FreightBooking,
  FreightDeadline,
  FreightDetails,
  FreightReceipt,
  type FreightTerms,
  type Offer,
} from '../bandastation/FreightBooking';
import { FreightStandings, type Standing } from '../bandastation/FreightStandings';
import { useBackend } from '../backend';
import { NtosWindow } from '../layouts';

type Page = 'overview' | 'offers' | 'manifest' | 'camera' | 'reputation' | 'access' | 'reviews';

type TradeNode = {
  id: string;
  name: string;
  level: number;
  connected: boolean;
  infrastructure: string;
  current: boolean;
  offerCount: number;
  routeCount: number;
  reputation: number;
  activeCount: number;
  routes: string[];
  offers: Offer[];
};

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
  status: 'active' | 'failed' | 'completed' | 'neutralized';
  manual?: boolean;
  terminalHandoffPending?: boolean;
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

type CrewMember = {
  id: string;
  name: string;
  role: string;
  status: string;
  isCaptain: boolean;
  permissions: string[];
};

type AccessProfile = {
  id: string;
  name: string;
  permissions: string[];
};

type AccessHistory = {
  time: string;
  event: string;
  actor: string;
  target: string;
  before: string[];
  after: string[];
};

type PassengerReview = {
  time: string;
  passenger: string;
  title: string | null;
  source: string;
  destination: string;
  rating: number;
  reputationDelta: number;
  review: string | null;
};

type Data = {
  missing: boolean;
  page: Page;
  manifestCount: number;
  ashore?: string[];
  reason?: string;
  ship: string;
  decks: number[];
  outpost: string | null;
  connectionStatus: string;
  permissions: string[];
  canAccept: boolean;
  canDeliver: boolean;
  canManageAccess: boolean;
  carrier: boolean;
  activeCount: number;
  reservedCount: number;
  limit: number;
  pending: boolean;
  cooldown: number;
  passengerCooldown: number;
  nodes: TradeNode[];
  contracts: Contract[];
  reviews: PassengerReview[];
  reputation: Standing[];
  access?: {
    guestCard?: { id: string; name: string; granted: boolean; full?: boolean };
    members: CrewMember[];
    history: AccessHistory[];
    profiles: AccessProfile[];
  } | null;
};


const permissionLabels: Record<string, string> = {
  VIEW: 'Просмотр',
  ACCEPT: 'Принятие заказов',
  DELIVER: 'Сдача грузов',
  MANAGE_ACCESS: 'Управление доступом',
};

const describePermissions = (permissions: string[]) =>
  permissions.map((key) => permissionLabels[key] || key).join(', ');

export const NtosFreightManager = () => {
  const { act, data } = useBackend<Data>();
  const page = data.page || 'overview';
  const setPage = (next: Page) => act('select_page', { page: next });
  const [selectedMember, setSelectedMember] = useState<string | null>(null);
  const [selectedNode, setSelectedNode] = useState<string | null>(null);

  if (data.missing) {
    return (
      <NtosWindow width={920} height={700}>
        <NtosWindow.Content>
          <NoticeBox danger>
            {data.reason || 'Корабельная логистика недоступна.'}
          </NoticeBox>
          <Button fluid onClick={() => act('refresh_connection')}>
            Обновить подключение
          </Button>
        </NtosWindow.Content>
      </NtosWindow>
    );
  }

  const guestCard = data.access?.guestCard;
  const accessMembers = data.access?.members || [];
  const activeMember =
    accessMembers.find((member) => member.id === selectedMember) ||
    accessMembers.find((member) => !member.isCaptain);
  const activeNode =
    data.nodes.find((node) => node.id === selectedNode) ||
    data.nodes.find((node) => node.current) ||
    data.nodes[0];

  const renderOverview = () => (
    <Stack vertical fill>
      {!!data.ashore?.length && (
        <NoticeBox>
          <Box bold>Вне борта · проверьте перед вылетом</Box>
          {data.ashore.map((entry) => <Box key={entry}>{entry}</Box>)}
          <Button mt={1} onClick={() => setPage('manifest')}>Проверить манифест</Button>
        </NoticeBox>
      )}
      {!!data.activeCount && !data.ashore?.length && (
        <NoticeBox success>Все активные отправления на борту · {data.activeCount}</NoticeBox>
      )}
      {!!data.carrier && !data.activeCount && !data.reservedCount && (
        <Section title="Первый рейс">
          <Box>1. Пристыкуйтесь к торговому узлу и откройте «Заказы».</Box>
          <Box>
            2. Начните с несрочного ящика. После принятия заберите его у терминала.
          </Box>
          <Box>3. Проверьте манифест перед вылетом. На узле назначения доставьте груз или пассажира к терминалу и выберите «Сдать перевозку».</Box>
          {!data.canAccept && <Box>Для принятия заказов попросите капитана назначить вас логистом.</Box>}
        </Section>
      )}
      <Section title="Состояние корабля">
        <LabeledList>
          <LabeledList.Item label="Корабль">{data.ship}</LabeledList.Item>
          <LabeledList.Item label="Связь">{data.connectionStatus}</LabeledList.Item>
          <LabeledList.Item label="Причал">{data.outpost || 'Нет связи с терминалом'}</LabeledList.Item>
          <LabeledList.Item label="Активные контракты">
            {data.activeCount}/{data.limit} · резерв {data.reservedCount}
          </LabeledList.Item>
        </LabeledList>
        {!!data.pending && (
          <NoticeBox>Ожидается ответ на предложение пассажирской перевозки.</NoticeBox>
        )}
        {!!data.cooldown && (
          <Box color="average">Следующее принятие заказа через {data.cooldown} с</Box>
        )}
        {!!data.passengerCooldown && (
          <Box color="average">Повторный поиск пассажира через {data.passengerCooldown} с</Box>
        )}
      </Section>
      <Section title="Быстрый переход">
        <Stack>
          {!!data.carrier && (
            <Stack.Item grow>
              <Button fluid icon="list" onClick={() => setPage('offers')}>
                Заказы у причала ({data.nodes.find((node) => node.current)?.offerCount || 0})
              </Button>
            </Stack.Item>
          )}
          <Stack.Item grow>
            <Button fluid icon="clipboard-list" onClick={() => setPage('manifest')}>
              Манифест ({data.manifestCount})
            </Button>
          </Stack.Item>
          <Stack.Item grow>
            <Button fluid icon="video" onClick={() => setPage('camera')}>
              Камера
            </Button>
          </Stack.Item>
        </Stack>
      </Section>
      {!!data.carrier && (
        <Section title="Торговые узлы в радиусе связи">
          {!data.nodes.length && <NoticeBox>Нет доступных торговых узлов в радиусе связи.</NoticeBox>}
          {data.nodes.map((node) => (
            <Button
              key={node.id}
              fluid
              mb={1}
              onClick={() => {
                setSelectedNode(node.id);
                setPage('offers');
              }}
            >
              <Stack align="center">
                <Stack.Item grow>
                  <Box bold>{node.name}</Box>
                  <Box color="label">
                    Z-{node.level} · {node.infrastructure} · репутация {node.reputation}/100
                  </Box>
                </Stack.Item>
                <Stack.Item>
                  {node.current ? 'Текущий узел' : 'Удалённый'}
                  {' · '}{node.offerCount} заказов · {node.routeCount} маршрутов
                  {' · '}{node.activeCount} активных перевозок
                </Stack.Item>
              </Stack>
            </Button>
          ))}
        </Section>
      )}
      <Section title="Разрешения">
        {data.permissions.map((permission) => (
          <Box key={permission}>{permissionLabels[permission] || permission}</Box>
        ))}
      </Section>
    </Stack>
  );

  const renderOffers = () => (
    <Stack vertical fill>
      <Section title="Торговые узлы в радиусе связи">
        {!data.nodes.length && (
          <NoticeBox>Нет доступных торговых узлов. Удалённые предложения появятся после восстановления связи.</NoticeBox>
        )}
        <Stack wrap>
          {data.nodes.map((node) => (
            <Stack.Item key={node.id}>
              <Button
                selected={activeNode?.id === node.id}
                onClick={() => setSelectedNode(node.id)}
              >
                {node.name}{node.current ? ' · Текущий' : ''}
              </Button>
            </Stack.Item>
          ))}
        </Stack>
      </Section>
      {!!activeNode && (
        <Section title={`Предложения: ${activeNode.name}`}>
          <Box color="label">
            {activeNode.current
              ? 'Корабль у причала. Заберите ящики и пассажиров у терминала узла.'
              : 'Удалённый просмотр. Принятие станет доступно только после физической стыковки с этим узлом.'}
          </Box>
          {!activeNode.offers.length && <NoticeBox>Нет доступных предложений по текущим маршрутам.</NoticeBox>}
          {activeNode.offers.map((offer) => (
            <Section key={offer.id} title={offer.destination}>
              <Stack align="center">
                <Stack.Item grow>
                  <Box bold color="good">Новый заказ</Box>
                  <FreightDetails offer={offer} />
                  {!!activeNode.current && !!data.canAccept && offer.kind === 'heavy' && !!offer.placementIssue && (
                    <Button icon="camera" onClick={() => setPage('camera')}>Выбрать место в трюме</Button>
                  )}
                  {(!offer.ready || !data.canAccept) && (
                    <Box color="bad">
                      {!activeNode.current
                        ? 'Только просмотр: требуется стыковка с узлом-источником.'
                        : !data.canAccept
                          ? 'Нет разрешения на принятие заказов. Обратитесь к капитану.'
                          : data.activeCount + data.reservedCount >= data.limit
                          ? 'Достигнут лимит активных и зарезервированных контрактов.'
                          : data.cooldown > 0
                            ? 'Действует задержка между принятием заказов.'
                            : offer.kind === 'passenger' && data.pending
                              ? 'Ожидается ответ на пассажирскую перевозку.'
                              : offer.kind === 'passenger' && data.passengerCooldown > 0
                                ? 'Действует задержка повторного поиска пассажира.'
                                : offer.kind === 'heavy' ? offer.placementIssue || 'Выберите левую клетку в камере.' : 'Место у терминала и безопасная атмосфера для пассажира проверяются при принятии.'}
                    </Box>
                  )}
                </Stack.Item>
                <Stack.Item>
                  <FreightBooking
                    offer={offer}
                    disabled={!data.canAccept || !activeNode.current || !offer.ready || offer.kind === 'heavy' || data.cooldown > 0 || data.activeCount + data.reservedCount >= data.limit}
                    accept={() => act('accept', { id: offer.id })}
                  />
                </Stack.Item>
              </Stack>
            </Section>
          ))}
        </Section>
      )}
    </Stack>
  );

  const renderReviews = () => (
    <Section title="Отзывы пассажиров">
      {!data.reviews?.length && <NoticeBox>Отзывов пока нет.</NoticeBox>}
      {data.reviews?.map((entry, index) => (
        <Section key={`${entry.time}-${index}`} title={entry.passenger}>
          <Box color="label">{entry.title} · {entry.source} → {entry.destination} · {entry.time}</Box>
          <Box>{entry.rating ? `Оценка: ${entry.rating}/5` : 'Без оценки'}</Box>
          <Box color={entry.reputationDelta < 0 ? 'bad' : entry.reputationDelta > 0 ? 'good' : 'label'}>
            Репутация: {entry.reputationDelta > 0 ? '+' : ''}{entry.reputationDelta}
          </Box>
          {entry.review && <Box style={{ whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>{entry.review}</Box>}
        </Section>
      ))}
    </Section>
  );

  const renderManifest = () => (
    <Section title="Манифест корабля">
      {!data.contracts.length && <NoticeBox>Контрактов пока нет.</NoticeBox>}
      {data.contracts.map((contract) => (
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
                : 'Оценка появится после завершения контракта и высадки пассажира. Оценка влияет на выплату и репутацию.'}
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
          ) : contract.manual || contract.terminalHandoffPending ? (
            <NoticeBox>{!data.canDeliver ? 'Нет разрешения на сдачу контрактов. Обратитесь к капитану.' : 'На узле подведите груз или пассажира к торговому терминалу → Сдать перевозку.'}</NoticeBox>
          ) : (
            <>
              {data.canDeliver ? (
                <Button icon="camera" onClick={() => setPage('camera')}>Открыть грузовую камеру для сдачи</Button>
              ) : <Box color="bad">Нет разрешения на сдачу контрактов. Обратитесь к капитану.</Box>}
            </>
          )}
        </Section>
      ))}
    </Section>
  );

  const renderCamera = () => (
    <Section title="Грузовые камеры" buttons={
      <Button icon="sync" onClick={() => act('refresh_cameras')}>Обновить</Button>
    }>
      <NoticeBox info>
        Активируйте камеру для штатного режима транспортной консоли.
        Выбирайте контейнер на игровом экране. Для погрузки откройте контракты
        через действие камеры. Для выхода используйте штатную кнопку завершения обзора.
      </NoticeBox>
      {!data.decks.length && <NoticeBox>Нет доступных грузовых камер.</NoticeBox>}
      {data.decks.map((z) => (
        <Stack key={z} align="center" mb={1}>
          <Stack.Item grow>Грузовая камера · палуба Z-{z}</Stack.Item>
          <Stack.Item>
            <Button icon="video" disabled={!data.canAccept && !data.canDeliver}
              onClick={() => act('activate_camera', { z })}>Активировать</Button>
          </Stack.Item>
        </Stack>
      ))}
    </Section>
  );

  const renderReputation = () => <FreightStandings reputation={data.reputation} />;

  const renderAccess = () => (
    <Stack vertical fill>
      <Section title="Гостевой пропуск">
        <Box color="label" mb={1}>
          ПКМ картой по КПК — вставить во второй слот. Alt + ПКМ — извлечь.
          Пропуск открывает пассажирские зоны на всех судах до отзыва.
        </Box>
        {guestCard ? (
          <Stack align="center">
            <Stack.Item grow>
              <Box bold>{guestCard.name}</Box>
              {guestCard.granted ? 'Проход разрешён' : 'Нет гостевого доступа'}
              <Box color="label">
                {guestCard.full
                  ? 'Выдан полный доступ капитана'
                  : 'Полного корабельного доступа нет'}
              </Box>
            </Stack.Item>
            <Stack.Item>
              <Button
                icon={guestCard.granted ? 'lock' : 'unlock'}
                onClick={() => act('guest_pass', {
                  card: guestCard.id,
                  grant: guestCard.granted ? 0 : 1,
                })}
              >
                {guestCard.granted ? 'Отозвать доступ' : 'Выдать доступ'}
              </Button>
            </Stack.Item>
            <Stack.Item>
              <Button
                icon={guestCard.full ? 'lock' : 'unlock'}
                onClick={() => act('ship_pass', {
                  card: guestCard.id,
                  grant: guestCard.full ? 0 : 1,
                })}
              >
                {guestCard.full
                  ? 'Снять полный доступ'
                  : 'Полный корабельный доступ'}
              </Button>
            </Stack.Item>
          </Stack>
        ) : (
          <Box>Дополнительный слот пуст.</Box>
        )}
      </Section>
      <Section title="Экипаж и разрешения">
        {!accessMembers.length && <NoticeBox>В списке нет доступных членов экипажа.</NoticeBox>}
        {accessMembers.map((member) => (
          <Button
            key={member.id}
            fluid
            selected={activeMember?.id === member.id}
            onClick={() => setSelectedMember(member.id)}
          >
            <Stack align="center">
              <Stack.Item grow>
                <Box bold>{member.name}</Box>
                <Box color="label">{member.role} · {member.status}</Box>
              </Stack.Item>
              <Stack.Item>
                {member.isCaptain
                  ? 'Капитан'
                  : describePermissions(member.permissions) || 'Нет доступа'}
              </Stack.Item>
            </Stack>
          </Button>
        ))}
      </Section>
      {!!activeMember && !activeMember.isCaptain && (
        <Section title={`Изменить права: ${activeMember.name}`}>
          <Box color="label">
            Право на закупки позволяет потратить весь доступный остаток на товары
            в узле стыковки. Премии выдаёт только капитан.
          </Box>
          <Stack mt={1} wrap>
            {(['VIEW', 'ACCEPT', 'DELIVER'] as const).filter((permission) => permission !== 'ACCEPT' || data.carrier).map((permission) => (
              <Stack.Item key={permission}>
                <Button
                  selected={activeMember.permissions.includes(permission)}
                  onClick={() => {
                    const hasPermission = activeMember.permissions.includes(permission);
                    const next = permission === 'VIEW'
                      ? hasPermission
                        ? []
                        : ['VIEW']
                      : hasPermission
                        ? activeMember.permissions.filter((current) => current !== permission)
                        : Array.from(new Set([...activeMember.permissions, 'VIEW', permission]));
                    act('set_access', { member: activeMember.id, permissions: next });
                  }}
                >
                  {permissionLabels[permission]}
                </Button>
              </Stack.Item>
            ))}
          </Stack>
          <Section title="Готовые профили">
            <Box color="label">Выберите профиль. Новое назначение полностью заменяет прежний набор прав.</Box>
            <Stack mt={1} wrap>
              {data.access?.profiles.map((profile) => (
                <Stack.Item key={profile.id}>
                  <Button
                    fluid
                    onClick={() =>
                      act('set_access', {
                        member: activeMember.id,
                        permissions: profile.permissions,
                      })
                    }
                  >
                    {profile.name}
                  </Button>
                </Stack.Item>
              ))}
            </Stack>
          </Section>
          <Button.Confirm
            key={activeMember.id}
            confirmContent={`Отозвать права у ${activeMember.name}?`}
            mt={1}
            color="bad"
            icon="times"
            onClick={() => act('set_access', { member: activeMember.id, permissions: [] })}
          >
            Отозвать все права
          </Button.Confirm>
        </Section>
      )}
      <Section title="Журнал изменений">
        {!data.access?.history.length && <NoticeBox>Изменений пока нет.</NoticeBox>}
        {data.access?.history.slice().reverse().map((entry, index) => (
          <Box key={`${entry.time}-${index}`} mb={1}>
            <Box bold>{entry.event}</Box>
            <Box>{entry.actor} → {entry.target}</Box>
            <Box color="label">
              {entry.time} · {describePermissions(entry.before) || 'нет'} → {describePermissions(entry.after) || 'нет'}
            </Box>
          </Box>
        ))}
      </Section>
    </Stack>
  );

  const pages: { id: Page; label: string }[] = [
    { id: 'overview', label: 'Обзор' },
    ...(data.carrier ? [{ id: 'offers' as Page, label: 'Заказы' }] : []),
    { id: 'manifest', label: 'Манифест' },
    { id: 'reviews', label: 'Отзывы' },
    { id: 'camera', label: 'Камера' },
    { id: 'reputation', label: 'Репутация' },
    ...(data.canManageAccess ? [{ id: 'access' as Page, label: 'Доступ' }] : []),
  ];

  const pageContent = {
    overview: renderOverview,
    offers: renderOffers,
    manifest: renderManifest,
    reviews: renderReviews,
    camera: renderCamera,
    reputation: renderReputation,
    access: renderAccess,
  };

  const visiblePage = pages.some((item) => item.id === page) ? page : 'overview';

  return (
    <NtosWindow width={960} height={740}>
      <NtosWindow.Content scrollable>
        <Section title={`Корабельная логистика · ${data.ship}`}>
          <Stack wrap>
            {pages.map((item) => (
              <Stack.Item key={item.id}>
                <Button selected={visiblePage === item.id} onClick={() => setPage(item.id)}>
                  {item.label}
                </Button>
              </Stack.Item>
            ))}
          </Stack>
        </Section>
        {pageContent[visiblePage]()}
      </NtosWindow.Content>
    </NtosWindow>
  );
};
