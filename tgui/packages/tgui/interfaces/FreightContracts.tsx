import { Box, Button, NoticeBox, Section } from 'tgui-core/components';
import { useBackend } from '../backend';
import { FreightContent, FreightIcon } from '../bandastation/FreightArt';
import { FreightTicket, type Offer } from '../bandastation/FreightBooking';
import { type Contract, ManifestEntry } from '../bandastation/ManifestEntry';
import { Window } from '../layouts';

type Data = {
  boarding?: string;
  page?: 'offers' | 'manifest';
  generation?: number;
  capacity?: boolean;
  canRedirect?: boolean;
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
  const {
    outpost,
    tile,
    cameraMode,
    cameraAvailable,
    pending,
    cooldown,
    limit,
    active_count,
    reserved_count,
    passenger_cooldown,
    offers,
    contracts,
    canAccept,
    canDeliver,
    carrier,
  } = data;
  const tab = carrier ? (data.page ?? 'offers') : 'manifest';
  if (data.boarding) {
    return (
      <Window width={520} height={560} title="Перенаправление груза">
        <FreightContent title="Перенаправление" context={data.boarding}>
          <Section title="Перенаправление груза">
            <Box mb={1}>
              Узлы выкупают перенаправленные партии сразу после стыковки за 40%
              тарифа. Перенос аннулирует прежнюю накладную. В списке только
              грузы на борту без аварий и постороннего содержимого.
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
          {!cameraAvailable && (
            <NoticeBox>Нет связи с грузовой камерой.</NoticeBox>
          )}
          {!data.capacity && (
            <NoticeBox>Нет свободных мест в манифесте.</NoticeBox>
          )}
          {data.canRedirect === false && (
            <NoticeBox danger>
              Нет разрешения на перенаправление груза. Обратитесь к капитану.
            </NoticeBox>
          )}
          {!data.items?.length && (
            <NoticeBox>Нет доступных партий на борту.</NoticeBox>
          )}
          {data.items?.map((item) => (
            <article className="FreightTicket" key={item.id}>
              <div className="FreightRow">
                <FreightIcon kind={item.kind} />
                <div className="FreightTicket__route">
                  <div className="FreightTicket__name">{item.name}</div>
                  <Box color="label">
                    {item.number} ·{' '}
                    {item.kind === 'heavy' ? 'Контейнер 3×1' : 'Ящик 1×1'}
                  </Box>
                </div>
                <div className="FreightTicket__terms">
                  <Box color="label">Выкуп</Box>
                  <span className="FreightPrice">{item.price} кр.</span>
                </div>
              </div>
              <div className="FreightTicket__foot">
                <Button.Confirm
                  disabled={data.canRedirect === false || !item.ready}
                  confirmContent="Подтвердить перенос?"
                  onClick={() =>
                    act('redirect', {
                      id: item.id,
                      tile,
                      generation: data.generation,
                    })
                  }
                >
                  {cameraMode && !item.ready && data.capacity
                    ? 'Выберите свободное место'
                    : 'Перенаправить'}
                </Button.Confirm>
              </div>
            </article>
          ))}
        </FreightContent>
      </Window>
    );
  }
  const blocked = cooldown > 0 || active_count + reserved_count >= limit;

  return (
    <Window width={560} height={640} title="Транспортные контракты">
      <FreightContent
        page={tab}
        title="Доставка"
        context={outpost || 'Нет стыковки'}
      >
        <div className="FreightRow">
          <div>
            <strong>
              В работе {active_count} из {limit}
            </strong>{' '}
            · Резерв {reserved_count}
          </div>
          <Button
            icon={cameraMode ? 'arrow-left' : 'video'}
            selected={!!cameraMode}
            disabled={!cameraMode && !cameraAvailable}
            onClick={() => act(cameraMode ? 'close_camera' : 'open_camera')}
          >
            {cameraMode ? 'Закрыть камеру' : 'Открыть камеру'}
          </Button>
          {cameraMode ? <Box color="good">Клетка · {tile || '—'}</Box> : null}
        </div>
        {cameraMode ? (
          <Box color="label" mt={0.5}>
            Перемещайтесь клавишами движения. Ctrl + ЛКМ выбирает клетку. Для
            контейнера нужны ещё две свободные клетки справа.
          </Box>
        ) : (
          <details className="FreightHelp">
            <summary>Как погрузить и сдать заказ</summary>
            Подведите пассажира или груз вплотную к терминалу назначения.
            Нажмите Alt + ЛКМ по терминалу. Для погрузки контейнера нужна
            камера.
          </details>
        )}
        {!cameraMode && !cameraAvailable && (
          <NoticeBox>
            Грузовая камера недоступна.
            {!!carrier && ' Ящики и пассажиров можно сдать у терминала.'}
          </NoticeBox>
        )}
        {active_count + reserved_count >= limit && (
          <NoticeBox>Все места заняты или зарезервированы.</NoticeBox>
        )}
        {!!pending && (
          <NoticeBox>
            Поиск пассажира. Обычные перевозки остаются доступны.
          </NoticeBox>
        )}
        {!!passenger_cooldown && (
          <Box color="average">
            Повторный поиск пассажира через {passenger_cooldown} с
          </Box>
        )}
        {!!cooldown && (
          <Box color="average">Новый заказ через {cooldown} с</Box>
        )}
        <div className="FreightNav">
          {!!carrier && (
            <Button
              icon="box"
              selected={tab === 'offers'}
              onClick={() =>
                act('select_page', {
                  page: 'offers',
                  generation: data.generation,
                })
              }
            >
              Заказы{tab === 'offers' ? ` · ${offers.length}` : ''}
            </Button>
          )}
          <Button
            icon="clipboard-list"
            selected={tab === 'manifest'}
            onClick={() =>
              act('select_page', {
                page: 'manifest',
                generation: data.generation,
              })
            }
          >
            Манифест{tab === 'manifest' ? ` · ${contracts.length}` : ''}
          </Button>
          <Button icon="chart-line" onClick={() => act('reputation')}>
            Репутация
          </Button>
        </div>
        {tab === 'offers' ? (
          <div>
            {!outpost && (
              <NoticeBox>
                Для получения заказов пристыкуйтесь к торговому узлу.
              </NoticeBox>
            )}
            {!!outpost && !offers.length && (
              <NoticeBox>
                Нет доступных предложений. Доска каждой корпорации обновляется
                раз в пять минут. Репутация определяет число доступных заказов.
              </NoticeBox>
            )}
            {offers.map((offer) => (
              <FreightTicket
                key={offer.id}
                offer={offer}
                source={outpost || 'Узел отправления'}
                disabled={
                  !canAccept ||
                  blocked ||
                  !offer.ready ||
                  (offer.kind === 'heavy' && (!cameraMode || !tile)) ||
                  (offer.kind === 'passenger' &&
                    (!!pending || passenger_cooldown > 0))
                }
                accept={() => act('accept', { id: offer.id, tile })}
              >
                {!canAccept ? (
                  <Box color="bad">
                    Нет разрешения на принятие заказов. Обратитесь к капитану.
                  </Box>
                ) : blocked ? null : !offer.ready &&
                  offer.kind === 'heavy' &&
                  !cameraMode ? (
                  <Box color="bad">
                    Откройте камеру. Для контейнера нужны три свободные клетки в
                    ряд.
                  </Box>
                ) : !offer.ready ? (
                  <Box color="bad">
                    {offer.kind === 'heavy'
                      ? offer.placementIssue ||
                        'Освободите выбранную клетку и две к востоку.'
                      : offer.kind === 'passenger'
                        ? 'Проверьте статус посадки, свободное место и атмосферу у терминала.'
                        : 'Освободите место рядом с терминалом узла.'}
                  </Box>
                ) : null}
              </FreightTicket>
            ))}
          </div>
        ) : (
          <div>
            {!contracts.length && (
              <NoticeBox>История перевозок пуста.</NoticeBox>
            )}
            {contracts.map((contract) => (
              <ManifestEntry contract={contract} key={contract.id}>
                {contract.nearConsole ? (
                  <>
                    <Box color="good">
                      {contract.manual
                        ? contract.kind === 'passenger'
                          ? 'Пассажир у терминала сдачи'
                          : 'Груз у терминала сдачи'
                        : contract.kind === 'passenger'
                          ? 'Пассажир рядом с консолью'
                          : 'Груз рядом с консолью'}
                    </Box>
                    {!canDeliver && (
                      <Box color="bad">
                        Нет разрешения на сдачу контрактов. Обратитесь к
                        капитану.
                      </Box>
                    )}
                    {!!canDeliver && !contract.ready && !contract.settling && (
                      <Box color="average">
                        Сдача пока недоступна: проверьте узел назначения,
                        состояние груза или пассажира и наличие активного
                        инцидента.
                      </Box>
                    )}
                    <Button
                      mt={1}
                      className="FreightPrimary"
                      icon="check"
                      disabled={
                        !canDeliver || !contract.ready || contract.settling
                      }
                      onClick={() => act('deliver_nearby', { id: contract.id })}
                    >
                      {contract.seized
                        ? 'Продать груз'
                        : contract.kind === 'passenger'
                          ? 'Начать высадку'
                          : 'Сдать груз'}
                    </Button>
                  </>
                ) : contract.manual || contract.terminalHandoffPending ? (
                  <NoticeBox>
                    {!canDeliver
                      ? 'Нет разрешения на сдачу контрактов. Обратитесь к капитану.'
                      : 'На узле откройте торговый терминал → Сдать перевозку.'}
                  </NoticeBox>
                ) : cameraMode ? (
                  <>
                    <Box color={contract.selected ? 'good' : 'label'}>
                      {contract.selected
                        ? 'Груз выбран камерой'
                        : 'Наведите камеру на груз'}
                    </Box>
                    {!canDeliver && (
                      <Box color="bad">
                        Нет разрешения на сдачу контрактов. Обратитесь к
                        капитану.
                      </Box>
                    )}
                    <Button
                      mt={1}
                      className="FreightPrimary"
                      icon="check"
                      disabled={!canDeliver || !contract.ready || !tile}
                      onClick={() => act('deliver', { id: contract.id, tile })}
                    >
                      {contract.seized
                        ? 'Продать груз'
                        : contract.kind === 'passenger'
                          ? 'Начать высадку'
                          : 'Сдать груз'}
                    </Button>
                  </>
                ) : (
                  <NoticeBox>
                    Для сдачи из трюма откройте камеру и выберите груз через
                    Ctrl + ЛКМ.
                  </NoticeBox>
                )}
              </ManifestEntry>
            ))}
          </div>
        )}
      </FreightContent>
    </Window>
  );
};
