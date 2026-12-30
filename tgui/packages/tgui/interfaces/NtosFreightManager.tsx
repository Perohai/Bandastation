import { useState } from 'react';
import {
  Box,
  Button,
  Icon,
  NoticeBox,
  Section,
  Stack,
} from 'tgui-core/components';
import { useBackend } from '../backend';
import { FreightContent } from '../bandastation/FreightArt';
import { FreightTicket, type Offer } from '../bandastation/FreightBooking';
import {
  FreightStandings,
  type FreightProgression,
  type Standing,
} from '../bandastation/FreightStandings';
import { type Contract, ManifestEntry } from '../bandastation/ManifestEntry';
import { NtosWindow } from '../layouts';

type Page =
  | 'overview'
  | 'offers'
  | 'manifest'
  | 'camera'
  | 'reputation'
  | 'access'
  | 'reviews';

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
  onHull: boolean;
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
  progress?: FreightProgression | null;
  access?: {
    guestCard?: { id: string; name: string; granted: boolean; full?: boolean };
    members: CrewMember[];
    history: AccessHistory[];
    profiles: AccessProfile[];
  } | null;
};

const pageIcons: Record<Page, string> = {
  overview: 'compass',
  offers: 'box',
  manifest: 'clipboard-list',
  reviews: 'star',
  camera: 'video',
  reputation: 'award',
  access: 'key',
};

const permissionLabels: Record<string, string> = {
  FINANCE_VIEW: 'Выписка',
  PURCHASE: 'Закупки',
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
        <FreightContent ntos title="Доставка">
          <NoticeBox danger>
            {data.reason || 'Корабельная логистика недоступна.'}
          </NoticeBox>
          <Button fluid onClick={() => act('refresh_connection')}>
            Обновить подключение
          </Button>
        </FreightContent>
      </NtosWindow>
    );
  }

  const guestCard = data.access?.guestCard;
  const accessMembers = data.access?.members || [];
  const activeMember =
    accessMembers.find((member) => member.id === selectedMember) ||
    accessMembers.find((member) => !member.isCaptain);
  const dockedNode = data.nodes.find((node) => node.current);
  const activeNode =
    data.nodes.find((node) => node.id === selectedNode) ||
    dockedNode ||
    data.nodes[0];

  const renderOverview = () => (
    <Stack vertical>
      <div className="FreightDispatch">
        <div>
          <div className="FreightMeta">
            <Icon name="location-dot" /> Текущий причал
          </div>
          <strong>{data.outpost || 'Нет стыковки'}</strong>
        </div>
        <div>
          <div className="FreightRow">
            <b>
              В работе {data.activeCount} из {data.limit}
            </b>
            <span className="FreightMeta">Резерв {data.reservedCount}</span>
          </div>
          <div className="FreightCapacity">
            {Array.from({ length: data.limit }, (_, i) => (
              <div
                key={i}
                className={
                  i < data.activeCount
                    ? 'is-active'
                    : i < data.activeCount + data.reservedCount
                      ? 'is-reserved'
                      : ''
                }
              />
            ))}
          </div>
        </div>
      </div>
      {!!data.ashore?.length && (
        <NoticeBox>
          <Box bold>Вне борта · проверьте перед вылетом</Box>
          {data.ashore.map((entry) => (
            <Box key={entry}>{entry}</Box>
          ))}
          <Button mt={1} onClick={() => setPage('manifest')}>
            Проверить манифест
          </Button>
        </NoticeBox>
      )}
      {!!data.activeCount && !data.ashore?.length && (
        <NoticeBox success>
          <Icon name="check-circle" /> Все активные отправления на борту ·{' '}
          {data.activeCount}
        </NoticeBox>
      )}
      {!!data.pending && <NoticeBox>Ожидается ответ пассажира.</NoticeBox>}
      {!!data.cooldown && (
        <Box color="average">Новый заказ через {data.cooldown} с</Box>
      )}
      {!!data.passengerCooldown && (
        <Box color="average">
          Повторный поиск пассажира через {data.passengerCooldown} с
        </Box>
      )}
      {!!data.carrier && !data.activeCount && !data.reservedCount && (
        <Section title="Первый рейс">
          Пристыкуйтесь к узлу и откройте «Заказы». Начните с несрочного ящика и
          заберите его у терминала. Перед вылетом проверьте манифест. У
          терминала назначения выберите «Сдать перевозку».
          {!data.canAccept && (
            <Box color="orange">
              Попросите капитана назначить вас логистом для принятия заказов.
            </Box>
          )}
        </Section>
      )}
      <div className="FreightShortcuts">
        {!!data.carrier && (
          <Button
            className="FreightPrimary"
            icon="list"
            onClick={() => {
              setSelectedNode(null);
              setPage('offers');
            }}
          >
            {dockedNode
              ? `Заказы у причала (${dockedNode.offerCount})`
              : 'Смотреть заказы'}
          </Button>
        )}
        <Button icon="clipboard-list" onClick={() => setPage('manifest')}>
          Манифест ({data.manifestCount})
        </Button>
        <Button icon="video" onClick={() => setPage('camera')}>
          Камера
        </Button>
      </div>
      {!!data.carrier && (
        <Section
          title="Пункты отправления"
          buttons={<Box color="label">{data.connectionStatus}</Box>}
        >
          {!data.nodes.length && (
            <Box color="label">Пункты появятся при восстановлении связи.</Box>
          )}
          <div className="FreightNodes">
            {data.nodes.map((node) => (
              <button
                type="button"
                key={node.id}
                onClick={() => {
                  setSelectedNode(node.id);
                  setPage('offers');
                }}
              >
                <span className="FreightNodeIcon">
                  <Icon name={node.current ? 'location-dot' : 'warehouse'} />
                </span>
                <div>
                  <b>{node.name}</b>{' '}
                  {node.current && (
                    <span className="FreightKicker">У причала</span>
                  )}
                  <div className="FreightMeta">
                    Z-{node.level} · Инфраструктура · {node.infrastructure}
                  </div>
                </div>
                <div>
                  <b>{node.offerCount}</b>
                  <span>Заказов</span>
                </div>
                <div>
                  <b>{node.routeCount}</b>
                  <span>Маршрутов</span>
                </div>
                <div>
                  <b>{node.activeCount}</b>
                  <span>В работе</span>
                </div>
                <div>
                  <b>{node.reputation}/100</b>
                  <span>Репутация</span>
                </div>
                <Icon name="chevron-right" />
              </button>
            ))}
          </div>
        </Section>
      )}
      <details className="FreightHelp">
        <summary>Мои разрешения</summary>
        {describePermissions(data.permissions)}
      </details>
    </Stack>
  );

  const renderOffers = () => (
    <Stack vertical>
      <Section title="Откуда забрать">
        {!data.nodes.length && (
          <NoticeBox>
            Нет доступных торговых узлов. Удалённые предложения появятся после
            восстановления связи.
          </NoticeBox>
        )}
        <Stack wrap>
          {data.nodes.map((node) => (
            <Stack.Item key={node.id}>
              <Button
                selected={activeNode?.id === node.id}
                onClick={() => setSelectedNode(node.id)}
              >
                {node.name}
                {node.current ? ' · Текущий' : ''}
              </Button>
            </Stack.Item>
          ))}
        </Stack>
      </Section>
      {!!activeNode && (
        <div>
          <Box color="label">
            {activeNode.current
              ? 'Корабль у причала. Заберите ящики и пассажиров у терминала узла.'
              : 'Удалённый просмотр. Принятие станет доступно только после физической стыковки с этим узлом.'}
          </Box>
          {!activeNode.offers.length && (
            <NoticeBox>
              Нет доступных предложений по текущим маршрутам.
            </NoticeBox>
          )}
          <div className="FreightGrid">
            {activeNode.offers.map((offer) => (
              <FreightTicket
                key={offer.id}
                offer={offer}
                source={activeNode.name}
                disabled={
                  !data.canAccept ||
                  !data.onHull ||
                  !activeNode.current ||
                  !offer.ready ||
                  offer.kind === 'heavy' ||
                  data.cooldown > 0 ||
                  data.activeCount + data.reservedCount >= data.limit
                }
                chooseTile={
                  activeNode.current &&
                  data.canAccept &&
                  data.onHull &&
                  offer.kind === 'heavy'
                    ? () => setPage('camera')
                    : undefined
                }
                accept={() => act('accept', { id: offer.id })}
              >
                {!!activeNode.current &&
                  (!offer.ready || !data.canAccept || !data.onHull) && (
                    <Box color="bad">
                      {!data.canAccept
                        ? 'Нет разрешения на принятие заказов. Обратитесь к капитану.'
                        : !data.onHull
                          ? 'Чтобы принять заказ, вернитесь на борт своего корабля.'
                          : data.activeCount + data.reservedCount >= data.limit
                            ? 'Достигнут лимит активных и зарезервированных контрактов.'
                            : data.cooldown > 0
                              ? 'Действует задержка между принятием заказов.'
                              : offer.kind === 'passenger' && data.pending
                                ? 'Ожидается ответ на пассажирскую перевозку.'
                                : offer.kind === 'passenger' &&
                                    data.passengerCooldown > 0
                                  ? 'Действует задержка повторного поиска пассажира.'
                                  : offer.kind === 'heavy'
                                    ? offer.placementIssue ||
                                      'Выберите левую клетку в камере.'
                                    : 'Место у терминала и безопасная атмосфера для пассажира проверяются при принятии.'}
                    </Box>
                  )}
              </FreightTicket>
            ))}
          </div>
        </div>
      )}
    </Stack>
  );

  const renderReviews = () => (
    <Section title="Отзывы пассажиров">
      {!data.reviews?.length && <NoticeBox>Отзывов пока нет.</NoticeBox>}
      {data.reviews?.map((entry, index) => (
        <Section key={`${entry.time}-${index}`} title={entry.passenger}>
          <Box color="label">
            {entry.title && `${entry.title} · `}
            {entry.source} → {entry.destination} · {entry.time}
          </Box>
          <Box my={0.5} color="orange">
            {!!entry.rating && <strong>{entry.rating}/5 </strong>}
            {entry.rating
              ? [1, 2, 3, 4, 5].map((star) => (
                  <Icon
                    key={star}
                    name={star <= entry.rating ? 'star' : 'star-o'}
                  />
                ))
              : 'Без оценки'}
          </Box>
          <Box
            color={
              entry.reputationDelta < 0
                ? 'bad'
                : entry.reputationDelta > 0
                  ? 'good'
                  : 'label'
            }
          >
            Репутация: {entry.reputationDelta > 0 ? '+' : ''}
            {entry.reputationDelta}
          </Box>
          {entry.review && (
            <Box style={{ whiteSpace: 'pre-wrap', overflowWrap: 'anywhere' }}>
              {entry.review}
            </Box>
          )}
        </Section>
      ))}
    </Section>
  );

  const renderManifest = () => (
    <div>
      {!data.contracts.length && <NoticeBox>Контрактов пока нет.</NoticeBox>}
      <div className="FreightGrid">
        {data.contracts.map((contract) => (
          <ManifestEntry contract={contract} key={contract.id}>
            {contract.manual || contract.terminalHandoffPending ? (
              <NoticeBox>
                {!data.canDeliver
                  ? 'Нет разрешения на сдачу контрактов. Обратитесь к капитану.'
                  : 'На узле подведите груз или пассажира к торговому терминалу → Сдать перевозку.'}
              </NoticeBox>
            ) : data.canDeliver ? (
              <Button icon="camera" onClick={() => setPage('camera')}>
                Открыть грузовую камеру для сдачи
              </Button>
            ) : (
              <Box color="bad">
                Нет разрешения на сдачу контрактов. Обратитесь к капитану.
              </Box>
            )}
          </ManifestEntry>
        ))}
      </div>
    </div>
  );

  const renderCamera = () => (
    <Section
      title="Грузовые камеры"
      buttons={
        <Button icon="sync" onClick={() => act('refresh_cameras')}>
          Обновить
        </Button>
      }
    >
      <NoticeBox info>
        Активируйте камеру нужной палубы. Выберите контейнер на игровом экране и
        откройте контракты через действие камеры. Чтобы вернуться, завершите
        обзор.
      </NoticeBox>
      {!data.decks.length && (
        <NoticeBox>Нет доступных грузовых камер.</NoticeBox>
      )}
      {data.decks.map((z) => (
        <Stack key={z} align="center" my={1}>
          <Stack.Item grow>
            <Icon name="layer-group" color="label" /> Палуба Z-{z}
          </Stack.Item>
          <Stack.Item>
            <Button
              icon="video"
              disabled={!data.onHull || (!data.canAccept && !data.canDeliver)}
              tooltip={
                !data.onHull
                  ? 'Необходимо находиться на борту корабля.'
                  : undefined
              }
              onClick={() => act('activate_camera', { z })}
            >
              Активировать
            </Button>
          </Stack.Item>
        </Stack>
      ))}
    </Section>
  );

  const renderReputation = () => (
    <FreightStandings
      reputation={data.reputation}
      progress={data.progress}
    />
  );

  const renderAccess = () => (
    <Stack vertical>
      <Section title="Гостевой пропуск">
        <Box color="label" mb={1}>
          ПКМ картой по КПК — вставить во второй слот. Alt + ПКМ — извлечь.
          Пропуск открывает пассажирские зоны на всех судах до отзыва.
        </Box>
        {guestCard ? (
          <Stack wrap align="center">
            <Stack.Item grow basis="12.9167rem">
              <Box bold>{guestCard.name}</Box>
              {guestCard.granted ? 'Проход разрешён' : 'Нет гостевого доступа'}
              <Box color="label">
                {guestCard.full
                  ? 'Выдан полный корабельный доступ'
                  : 'Полного корабельного доступа нет'}
              </Box>
            </Stack.Item>
            <Stack.Item>
              <Button
                icon={guestCard.granted ? 'lock' : 'unlock'}
                onClick={() =>
                  act('guest_pass', {
                    card: guestCard.id,
                    grant: guestCard.granted ? 0 : 1,
                  })
                }
              >
                {guestCard.granted ? 'Отозвать доступ' : 'Выдать доступ'}
              </Button>
            </Stack.Item>
            <Stack.Item>
              <Button
                icon={guestCard.full ? 'lock' : 'unlock'}
                onClick={() =>
                  act('ship_pass', {
                    card: guestCard.id,
                    grant: guestCard.full ? 0 : 1,
                  })
                }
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
        {!accessMembers.length && (
          <NoticeBox>В списке нет доступных членов экипажа.</NoticeBox>
        )}
        {accessMembers.map((member) => (
          <Button
            key={member.id}
            fluid
            selected={activeMember?.id === member.id}
            onClick={() => setSelectedMember(member.id)}
          >
            <div className="FreightRow FreightMember">
              <div>
                <Box bold>{member.name}</Box>
                <Box color="label">
                  {member.role} · {member.status}
                </Box>
              </div>
              <div>
                {member.isCaptain
                  ? 'Капитан'
                  : describePermissions(member.permissions) || 'Нет доступа'}
              </div>
            </div>
          </Button>
        ))}
      </Section>
      {!!activeMember && !activeMember.isCaptain && (
        <Section title={`Изменить права: ${activeMember.name}`}>
          <Box color="label">
            Для приёма и сдачи заказов нужен просмотр. Если его отключить,
            оба права будут отозваны.
          </Box>
          <Stack mt={1} wrap>
            {(['VIEW', 'ACCEPT', 'DELIVER'] as const)
              .filter((permission) => permission !== 'ACCEPT' || data.carrier)
              .map((permission) => (
                <Stack.Item key={permission}>
                  <Button
                    selected={activeMember.permissions.includes(permission)}
                    onClick={() => {
                      const hasPermission =
                        activeMember.permissions.includes(permission);
                      const next =
                        permission === 'VIEW'
                          ? hasPermission
                            ? []
                            : ['VIEW']
                          : hasPermission
                            ? activeMember.permissions.filter(
                                (current) => current !== permission,
                              )
                            : Array.from(
                                new Set([
                                  ...activeMember.permissions,
                                  'VIEW',
                                  permission,
                                ]),
                              );
                      act('set_access', {
                        member: activeMember.id,
                        permissions: next,
                      });
                    }}
                  >
                    {permissionLabels[permission]}
                  </Button>
                </Stack.Item>
              ))}
          </Stack>
          <Section title="Готовые профили">
            <Box color="label">
              Профиль заменяет только права логистики. Права на просмотр счёта,
              выплаты и торговлю капитан меняет в приложении «Банк корабля».
            </Box>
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
            confirmContent={`Отозвать права логистики у ${activeMember.name}?`}
            mt={1}
            color="bad"
            icon="times"
            onClick={() =>
              act('set_access', { member: activeMember.id, permissions: [] })
            }
          >
            Отозвать права логистики
          </Button.Confirm>
        </Section>
      )}
      <Section title="Журнал изменений">
        {!data.access?.history.length && (
          <NoticeBox>Изменений пока нет.</NoticeBox>
        )}
        {data.access?.history
          .slice()
          .reverse()
          .map((entry, index) => (
            <Box key={`${entry.time}-${index}`} mb={1}>
              <Box bold>{entry.event}</Box>
              <Box>
                {entry.actor} → {entry.target}
              </Box>
              <Box color="label">
                {entry.time} · {describePermissions(entry.before) || 'нет'} →{' '}
                {describePermissions(entry.after) || 'нет'}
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
    ...(data.canManageAccess
      ? [{ id: 'access' as Page, label: 'Доступ' }]
      : []),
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

  const visiblePage = pages.some((item) => item.id === page)
    ? page
    : 'overview';

  return (
    <NtosWindow width={960} height={740}>
      <FreightContent
        ntos
        page={visiblePage}
        title="Доставка"
        context={data.ship}
      >
        <div className="FreightNav">
          {pages.map((item) => (
            <Button
              key={item.id}
              icon={pageIcons[item.id]}
              selected={visiblePage === item.id}
              onClick={() => setPage(item.id)}
            >
              {item.label}
            </Button>
          ))}
        </div>
        {pageContent[visiblePage]()}
      </FreightContent>
    </NtosWindow>
  );
};
