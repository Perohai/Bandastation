import { useEffect, useRef, useState } from 'react';
import {
  Box,
  Button,
  Icon,
  Input,
  NoticeBox,
  Section,
  Tabs,
  TextArea,
} from 'tgui-core/components';
import { useBackend } from '../backend';
import { FreightContent } from '../bandastation/FreightArt';
import { NtosWindow } from '../layouts';

const labels = {
  take: 'Взять на корабль',
  release: 'Отказаться',
  ready: 'Мы на месте',
  complete: 'Подтвердить получение',
  reopen: 'Вернуть на биржу',
  cancel: 'Снять заказ',
  extend: 'Продлить',
};

type Order = {
  id: string;
  revision: number;
  customer: string;
  crew: string | null;
  details: string;
  meeting: string;
  posted: string;
  expiresIn: number | null;
  price: number;
  status: string;
  mine: boolean;
  archived: boolean;
  actions: (keyof typeof labels)[];
};

type Data = {
  denied?: boolean;
  error: string | null;
  ship: string | null;
  posts: number;
  actionSerial: number;
  lastAction: keyof typeof labels | null;
  rows: Order[];
};

export function NtosDeliveryBoard() {
  const { data } = useBackend<Data>();

  return (
    <NtosWindow width={520} height={620}>
      <FreightContent title="Биржа" context={data.ship || 'Станция'} ntos>
        {data.denied ? (
          <NoticeBox>
            Держите КПК при себе. Для публикации нужна личная карта сотрудника
            станции, для перевозки — регистрация в экипаже лицензированного
            перевозчика.
          </NoticeBox>
        ) : (
          <Board key={data.ship || data.posts} />
        )}
      </FreightContent>
    </NtosWindow>
  );
}

function Board() {
  const { data, act } = useBackend<Data>();
  const [tab, setTab] = useState('Биржа');
  const [details, setDetails] = useState('');
  const [meeting, setMeeting] = useState('');
  const [price, setPrice] = useState('');
  const validPrice = /^\d{1,7}$/.test(price) && Number(price) <= 1000000;
  const tabs = ['Биржа', 'Мои', 'Архив'];
  if (!data.ship) {
    tabs.push('Разместить');
  }
  const [query, setQuery] = useState('');
  const seenAction = useRef(data.actionSerial);
  useEffect(() => {
    if (seenAction.current === data.actionSerial) {
      return;
    }
    seenAction.current = data.actionSerial;
    if (data.lastAction) {
      setQuery('');
      setTab(
        data.lastAction === 'complete' || data.lastAction === 'cancel'
          ? 'Архив'
          : 'Мои',
      );
    }
  }, [data.actionSerial, data.lastAction]);
  const [byPrice, setByPrice] = useState(false);
  const rows = data.rows.filter((order) =>
    tab === 'Архив'
      ? order.archived
      : !order.archived && (tab === 'Мои' ? order.mine : !order.crew),
  );

  const search = query.trim().toLowerCase();
  const orders = rows.filter((order) =>
    [order.details, order.customer, order.meeting, order.crew, order.id]
      .join(' ')
      .toLowerCase()
      .includes(search),
  );
  if (byPrice) orders.sort((a, b) => b.price - a.price);
  return (
    <>
      <Tabs>
        {tabs.map((name) => (
          <Tabs.Tab
            key={name}
            selected={tab === name}
            onClick={() => {
              setQuery('');
              setTab(name);
            }}
          >
            {name}
          </Tabs.Tab>
        ))}
      </Tabs>
      <Box color="label" mb={1}>
        <Icon name="handshake" /> Расчёт при встрече. КПК деньги не списывает.
      </Box>
      {!!data.error && <NoticeBox danger>{data.error}</NoticeBox>}
      {tab === 'Разместить' ? (
        <Section title="Новый заказ">
          <Box mb={1}>Что доставить и в каком количестве?</Box>
          <TextArea
            fluid
            height="7.5rem"
            maxLength={320}
            placeholder="Например, два ящика свежих фруктов для бара"
            value={details}
            onChange={setDetails}
          />
          <Box my={1}>Где встретиться и как с вами связаться?</Box>
          <Input
            fluid
            maxLength={100}
            placeholder="Бар, у стойки. Спросить по общей связи."
            value={meeting}
            onChange={setMeeting}
          />
          <Box my={1}>Вознаграждение в кредитах, 0 — по договорённости</Box>
          <Input
            fluid
            maxLength={7}
            placeholder="От 0 до 1 000 000"
            value={price}
            onChange={setPrice}
          />
          {!!price && !validPrice && (
            <Box color="bad">Введите целое число от 0 до 1 000 000.</Box>
          )}
          <Box my={1} color="label">
            Ваше имя и условия сразу появятся на бирже. До трёх активных
            заказов, одна публикация в минуту.
          </Box>
          <Button
            fluid
            className="FreightPrimary"
            icon="plus"
            disabled={!details.trim() || !meeting.trim() || !validPrice}
            onClick={() =>
              act('post', { details, meeting, price: Number(price) })
            }
          >
            Опубликовать
          </Button>
        </Section>
      ) : (
        <>
          <div className="FreightSearch">
            <Input
              fluid
              placeholder="Заказ, имя или место встречи"
              value={query}
              onChange={setQuery}
            />
            <Button
              icon="sort-amount-down"
              selected={byPrice}
              onClick={() => setByPrice(!byPrice)}
            >
              По цене
            </Button>
          </div>
          <Box color="label">
            {tab === 'Архив'
              ? 'Последние 15 закрытых заказов'
              : tab === 'Мои'
                ? 'Активные заказы'
                : data.ship
                  ? 'До трёх заказов на корабль. Принятые — в «Мои».'
                  : 'Свободные заказы станции'}
          </Box>
          {!orders.length && (
            <NoticeBox>
              {search
                ? 'Совпадений нет. Измените запрос.'
                : 'Здесь пока нет заказов.'}
            </NoticeBox>
          )}
          {orders.map((order) => (
            <article className="FreightTicket" key={order.id}>
              <div className="FreightRow">
                <span className="FreightKicker">
                  {order.status} · №{order.id}
                </span>
                <span className="FreightPrice">
                  {order.price
                    ? `${order.price.toLocaleString('ru-RU')} кр.`
                    : 'По договорённости'}
                </span>
              </div>
              <Box
                bold
                my={1}
                fontSize="1.15rem"
                style={{ whiteSpace: 'pre-wrap' }}
              >
                {order.details}
              </Box>
              <div className="FreightRow">
                <Box>
                  <Icon name="user" color="label" /> {order.customer}
                </Box>
                <Box color="label">
                  <Icon name="clock" /> {order.posted}
                </Box>
              </div>
              <Box mt={0.5}>
                <Icon name="location-dot" color="label" /> Встреча ·{' '}
                {order.meeting}
              </Box>
              {!order.archived &&
                !order.crew &&
                order.expiresIn !== null && (
                  <Box
                    mt={0.5}
                    color={order.expiresIn <= 300 ? 'average' : 'label'}
                  >
                    <Icon name="hourglass-half" /> До истечения ·{' '}
                    {Math.max(1, Math.ceil(order.expiresIn / 60))} мин.
                  </Box>
                )}
              {!!order.crew && !order.archived && (
                <div className="FreightTracking">
                  <span className="is-done">Принят</span>
                  <span className="is-done">В пути</span>
                  <span
                    className={order.status === 'На месте' ? 'is-done' : ''}
                  >
                    На месте
                  </span>
                  <span>Получен</span>
                </div>
              )}
              {!!order.crew && (
                <Box mt={0.5}>
                  <Icon name="shuttle-space" color="label" /> Перевозчик ·{' '}
                  {order.crew}
                </Box>
              )}
              {!!order.actions.length && (
                <div className="FreightTicket__foot">
                  {order.actions.map((action) => (
                    <Button.Confirm
                      key={action}
                      className={
                        ['take', 'ready', 'complete'].includes(action)
                          ? 'FreightPrimary'
                          : undefined
                      }
                      color={action === 'cancel' ? 'bad' : undefined}
                      confirmContent="Подтвердить?"
                      onClick={() => {
                        act(action, { id: order.id, revision: order.revision });
                      }}
                    >
                      {labels[action]}
                    </Button.Confirm>
                  ))}
                </div>
              )}
            </article>
          ))}
        </>
      )}
    </>
  );
}
