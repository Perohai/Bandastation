import { useState } from 'react';
import {
  Box,
  Button,
  ByondUi,
  LabeledList,
  NoticeBox,
  ProgressBar,
  Section,
  Stack,
} from 'tgui-core/components';
import { FreightBooking } from '../bandastation/FreightBooking';
import { useBackend } from '../backend';
import { NtosWindow } from '../layouts';

type Page = 'overview' | 'offers' | 'manifest' | 'camera' | 'reputation' | 'finance' | 'access' | 'reviews';

type Offer = {
  id: string;
  destination: string;
  kind: string;
  reward: number;
  express: boolean;
  durationMinutes: number;
  shipment: string;
  ready: boolean;
};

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

type Contract = {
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
  reward: number;
  rewardPaid?: boolean;
  detentionBonus?: number;
  express: boolean;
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
  incident?: string;
  incidentSeconds: number;
};

type Standing = {
  name: string;
  value: number;
  tier: string;
  completed: number;
  failed: number;
  passenger?: boolean;
  neutralized?: number;
  agentChance?: number;
  hostileChance?: number;
  last_delta?: number;
  last_reason?: string;
};

type FinanceEntry = {
  time: string;
  type: string;
  contract: string;
  source: string;
  destination: string;
  amount: number;
  balance: number;
  posted_amount?: number;
  debt_collected?: number;
  debt_change?: number;
  debt?: number;
  rating?: number | null;
  fare?: number;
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
  reason?: string;
  mapRef: string;
  ship: string;
  camera: string | null;
  cameraAvailable: boolean;
  decks: number[];
  selectedDeck: number | null;
  selectedTile: string | null;
  tile: string | null;
  outpost: string | null;
  connectionStatus: string;
  permissions: string[];
  canAccept: boolean;
  canDeliver: boolean;
  canViewFinance: boolean;
  canManageAccess: boolean;
  quartermasterRestricted: boolean;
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
  finance?: {
    balance: number;
    debt: number;
    history: FinanceEntry[];
  } | null;
  access?: {
    members: CrewMember[];
    history: AccessHistory[];
    profiles: AccessProfile[];
  } | null;
};

const kindLabels: Record<string, string> = {
  crate: 'Ящик · 1 тайл',
  heavy: 'Контейнер · 3×1 тайла',
  passenger: 'Пассажир',
};

const permissionLabels: Record<string, string> = {
  VIEW: 'Просмотр',
  ACCEPT: 'Принятие заказов',
  DELIVER: 'Сдача грузов',
  FINANCE_VIEW: 'Финансы',
  MANAGE_ACCESS: 'Управление доступом',
};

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
      <Section title="Состояние корабля">
        <LabeledList>
          <LabeledList.Item label="Корабль">{data.ship}</LabeledList.Item>
          <LabeledList.Item label="Связь">{data.connectionStatus}</LabeledList.Item>
          <LabeledList.Item label="Палуба">{data.selectedDeck === null ? 'Нет камеры' : `Z-${data.selectedDeck}`}</LabeledList.Item>
          <LabeledList.Item label="Выбранный тайл">{data.selectedTile || 'Не выбран'}</LabeledList.Item>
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
          <Stack.Item grow>
            <Button fluid icon="list" onClick={() => setPage('offers')}>
              Заказы ({data.nodes.reduce((count, node) => count + node.offerCount, 0)})
            </Button>
          </Stack.Item>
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
      <Section title="Разрешения">
        {data.permissions.map((permission) => (
          <Box key={permission}>{permissionLabels[permission] || permission}</Box>
        ))}
      </Section>
      {!!data.canViewFinance && (
        <Section title="Счёт корабля">
          <Box bold>{data.finance?.balance ?? 0} кредитов</Box>
          <Box color={(data.finance?.debt ?? 0) > 0 ? 'bad' : 'label'}>Задолженность: {data.finance?.debt ?? 0} кр.</Box>
          <Button mt={1} onClick={() => setPage('finance')}>
            Открыть финансовую историю
          </Button>
        </Section>
      )}
    </Stack>
  );

  const renderOffers = () => (
    <Stack vertical fill>
      <Section title="Торговые узлы в радиусе связи">
        {data.quartermasterRestricted && (
          <NoticeBox>
            Квартирмейстеру станции доступны только пассажирские перевозки. Обычная торговля остаётся доступной.
          </NoticeBox>
        )}
        {!data.nodes.length && (
          <NoticeBox>Нет доступных торговых узлов. Удалённые предложения появятся после восстановления связи.</NoticeBox>
        )}
        <Stack>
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
              ? 'Корабль пристыкован к источнику: доступно принятие после серверной проверки.'
              : 'Удалённый просмотр. Принятие станет доступно только после физической стыковки с этим узлом.'}
          </Box>
          {!activeNode.offers.length && <NoticeBox>Нет доступных предложений по текущим маршрутам.</NoticeBox>}
          {activeNode.offers.map((offer) => (
            <Stack key={offer.id} align="center" mb={1}>
              <Stack.Item grow>
                <Box bold>{offer.destination}</Box>
                <Box color="label">{kindLabels[offer.kind]} · {offer.shipment}</Box>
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
                              : offer.kind === 'heavy' ? 'Выберите свободный тайл в поле зрения камеры.' : 'Освободите место рядом с терминалом узла; для пассажира также нужна безопасная атмосфера.'}
                  </Box>
                )}
              </Stack.Item>
              <Stack.Item>
                <FreightBooking
                  offer={offer}
                  disabled={!data.canAccept || !activeNode.current || !offer.ready || (offer.kind === 'heavy' && !data.tile) || data.cooldown > 0 || data.activeCount + data.reservedCount >= data.limit}
                  accept={() => act('accept', { id: offer.id, tile: data.tile })}
                />
              </Stack.Item>
            </Stack>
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
          <Box color="label">
            {kindLabels[contract.kind]} · {contract.reward} кр.
            {contract.status === 'active' && (
              <> · Осталось {Math.floor(contract.seconds / 60)} мин {contract.seconds % 60} с</>
            )}
          </Box>
          {contract.kind === 'passenger' && (contract.status === 'active' || contract.status === 'completed') && (
            <Box color="label">
              {contract.status === 'completed'
                ? `Оценка: ${contract.rating ? `${contract.rating}/5` : 'без оценки'} · Тариф ${contract.fare} кр.`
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
                  : `Нейтральное завершение: ${contract.failure_reason || 'Поездка закрыта без согласия'}. Выплачено ${contract.reward} кр. (100% тарифа), репутация не изменена. Персонаж остаётся в игре.`
                : `Опасный пассажир нейтрализован: ${contract.failure_reason || 'Контракт закрыт'}. Без выплаты.`}
            </Box>
          ) : contract.status === 'failed' ? (
            <Box color="bad">Провален: {contract.failure_reason || 'Нарушены условия перевозки'}</Box>
          ) : contract.status === 'completed' ? (
            <Box color="good">Доставлен. Награда перечислена на счёт корабля.</Box>
          ) : contract.manual || contract.terminalHandoffPending ? (
            <NoticeBox>{!data.canDeliver ? 'Нет разрешения на сдачу контрактов. Обратитесь к капитану.' : contract.stage || 'Подведите груз или пассажира к терминалу назначения и подтвердите ручную сдачу.'}</NoticeBox>
          ) : (
            <>
              <Box color={contract.selected ? 'good' : 'label'}>
                {contract.selected ? 'Груз выбран камерой' : 'Наведите камеру на груз'}
              </Box>
              {!data.canDeliver && <Box color="bad">Нет разрешения на сдачу контрактов. Обратитесь к капитану.</Box>}
              <Button
                mt={1}
                icon="check"
                disabled={!data.canDeliver || !contract.ready || !data.tile}
                onClick={() => act('deliver', { id: contract.id, tile: data.tile })}
              >
                {contract.kind === 'passenger' ? 'Высадить пассажира' : 'Сдать груз'}
              </Button>
            </>
          )}
        </Section>
      ))}
    </Section>
  );

  const renderCamera = () => (
    <Stack vertical fill>
      <Section title="Выбор палубы">
        <Stack align="center">
          {data.decks.map((z) => (
            <Stack.Item key={z}>
              <Button selected={data.selectedDeck === z} onClick={() => act('select_deck', { z })}>
                Z-{z}
              </Button>
            </Stack.Item>
          ))}
          <Stack.Item grow />
          <Stack.Item>
            <Button
              icon="times"
              disabled={!data.selectedTile}
              onClick={() => act('clear_selection')}
            >
              Сбросить выбор
            </Button>
          </Stack.Item>
        </Stack>
      </Section>
      <Section title={data.camera || 'Грузовая камера'}>
        {data.cameraAvailable ? (
          <ByondUi
            height="400px"
            width="100%"
            params={{ id: data.mapRef, type: 'map' }}
          />
        ) : (
          <NoticeBox>Грузовая камера недоступна. Просмотр контрактов и управление доступом остаются доступными.</NoticeBox>
        )}
      </Section>
      <NoticeBox info>
        {data.selectedTile
          ? `Выбранный тайл: ${data.selectedTile}`
          : 'Выберите тайл внутри грузовой зоны. Размещение контейнера проверяется сервером.'}
      </NoticeBox>
    </Stack>
  );

  const renderReputation = () => (
    <Section title="Репутация перевозчика">
      {data.reputation.map((standing) => (
        <Section key={standing.name} title={standing.name}>
          <Stack align="center">
            <Stack.Item grow>
              <Box color={standing.value >= 60 ? 'good' : standing.value < 40 ? 'bad' : 'label'}>
                {standing.tier}
              </Box>
            </Stack.Item>
            <Stack.Item>{standing.value}/100</Stack.Item>
          </Stack>
          <ProgressBar value={standing.value} maxValue={100}>
            {standing.value}/100
          </ProgressBar>
          <Box color="label">
            Успешно: {standing.completed} · Провалено: {standing.failed}
          </Box>
          {standing.passenger && (
            <Box color="label">
              Задержано или нейтрализовано: {standing.neutralized || 0} · Агенты: {standing.agentChance}% · Опасные пассажиры: {standing.hostileChance}% (если наблюдателю разрешена роль предателя)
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
  );

  const renderFinance = () => (
    <Stack vertical fill>
      <Section title="Счёт корабля">
        <Box bold fontSize="24px">{data.finance?.balance ?? 0} кр.</Box>
        <Box color={(data.finance?.debt ?? 0) > 0 ? 'bad' : 'label'}>Задолженность: {data.finance?.debt ?? 0} кр.</Box>
        <Box color="label">Поступления сначала погашают задолженность, остаток доступен экипажу. Если средств не хватает на отрицательную корректировку тарифа, непогашенная часть становится долгом.</Box>
      </Section>
      {!!data.canManageAccess && (
        <Section title="Премии экипажу">
          <Box color="label" mb={1}>
            Выберите получателя и подтвердите сумму. Деньги поступят на личный счёт.
          </Box>
          {accessMembers.map((member) => (
            <Stack key={member.id} align="center" mb={1}>
              <Stack.Item grow>
                <Box bold>{member.name}</Box>
                <Box color="label">{member.role} · {member.status}</Box>
              </Stack.Item>
              {[100, 250, 500].map((amount) => (
                <Stack.Item key={amount}>
                  <Button.Confirm
                    disabled={(data.finance?.balance ?? 0) < amount}
                    confirmContent={`Выдать ${amount} кр.?`}
                    onClick={() => act('pay_bonus', {
                      member: member.id,
                      amount,
                    })}
                  >
                    {amount} кр.
                  </Button.Confirm>
                </Stack.Item>
              ))}
            </Stack>
          ))}
        </Section>
      )}
      <Section title="История операций">
        {!data.finance?.history.length && <NoticeBox>Операций пока нет.</NoticeBox>}
        {data.finance?.history.map((entry, index) => (
          <Section key={`${entry.time}-${index}`} title={entry.contract}>
            <Box>{entry.source} → {entry.destination}</Box>
            <Box color="label">
              {({ income: 'Оплата контракта', detention_bonus: 'Премия за задержание', freight_rating: 'Корректировка тарифа', bonus: 'Премия экипажу' } as Record<string, string>)[entry.type] || entry.type}
            </Box>
            <Box>Номинальная сумма: {entry.amount > 0 ? '+' : ''}{entry.amount} кр.</Box>
            <Box color={(entry.posted_amount ?? entry.amount) > 0 ? 'good' : 'label'}>
              Изменение баланса: {(entry.posted_amount ?? entry.amount) > 0 ? '+' : ''}{entry.posted_amount ?? entry.amount} кр. · Баланс {entry.balance} кр.
            </Box>
            <Box color="label">Погашено долга: {entry.debt_collected ?? Math.max(0, -(entry.debt_change ?? 0))} кр.</Box>
            <Box color="label">
              Изменение долга: {(entry.debt_change ?? -(entry.debt_collected ?? 0)) > 0 ? '+' : ''}{entry.debt_change ?? -(entry.debt_collected ?? 0)} кр.
              {entry.debt != null && <> · Долг после операции: {entry.debt} кр.</>}
            </Box>
            {entry.rating != null && entry.fare != null && (
              <Box color="label">
                {entry.rating ? `Оценка ${entry.rating}/5` : 'Без оценки'} · Тариф {entry.fare} кр.
              </Box>
            )}
            <Box color="label">{entry.time}</Box>
          </Section>
        ))}
      </Section>
    </Stack>
  );

  const renderAccess = () => (
    <Stack vertical fill>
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
                  : member.permissions.map((p) => permissionLabels[p] || p).join(', ') || 'Нет доступа'}
              </Stack.Item>
            </Stack>
          </Button>
        ))}
      </Section>
      {!!activeMember && !activeMember.isCaptain && (
        <Section title={`Изменить права: ${activeMember.name}`}>
          <Box color="label">Права можно настроить вручную либо применить готовый профиль.</Box>
          <Stack mt={1}>
            {(['VIEW', 'ACCEPT', 'DELIVER', 'FINANCE_VIEW'] as const).map((permission) => (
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
            <Stack mt={1}>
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
          <Button
            mt={1}
            color="bad"
            icon="times"
            onClick={() => act('set_access', { member: activeMember.id, permissions: [] })}
          >
            Отозвать все права
          </Button>
        </Section>
      )}
      <Section title="Журнал изменений">
        {!data.access?.history.length && <NoticeBox>Изменений пока нет.</NoticeBox>}
        {data.access?.history.slice().reverse().map((entry, index) => (
          <Box key={`${entry.time}-${index}`} mb={1}>
            <Box bold>{entry.event}</Box>
            <Box>{entry.actor} → {entry.target}</Box>
            <Box color="label">
              {entry.time} · {entry.before.join(', ') || 'нет'} → {entry.after.join(', ') || 'нет'}
            </Box>
          </Box>
        ))}
      </Section>
    </Stack>
  );

  const pages: { id: Page; label: string }[] = [
    { id: 'overview', label: 'Обзор' },
    { id: 'offers', label: 'Заказы' },
    { id: 'manifest', label: 'Манифест' },
    { id: 'reviews', label: 'Отзывы' },
    { id: 'camera', label: 'Камера' },
    { id: 'reputation', label: 'Репутация' },
    ...(data.canViewFinance ? [{ id: 'finance' as Page, label: 'Финансы' }] : []),
    ...(data.canManageAccess ? [{ id: 'access' as Page, label: 'Доступ' }] : []),
  ];

  const pageContent = {
    overview: renderOverview,
    offers: renderOffers,
    manifest: renderManifest,
    reviews: renderReviews,
    camera: renderCamera,
    reputation: renderReputation,
    finance: renderFinance,
    access: renderAccess,
  };

  const visiblePage = pages.some((item) => item.id === page) ? page : 'overview';

  return (
    <NtosWindow width={960} height={740}>
      <NtosWindow.Content scrollable>
        <Section title={`Корабельная логистика · ${data.ship}`}>
          <Stack>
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
