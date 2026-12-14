import { useState } from 'react';
import {
  Box,
  Button,
  Input,
  NoticeBox,
  Section,
  Tabs,
  TextArea,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { NtosWindow } from '../layouts';

const labels = {
  take: 'Взять на корабль',
  release: 'Отказаться',
  ready: 'Мы на месте',
  complete: 'Подтвердить получение',
  reopen: 'Вернуть на биржу',
  cancel: 'Снять заказ',
};

type Order = {
  id: string;
  revision: number;
  customer: string;
  crew: string | null;
  details: string;
  meeting: string;
  posted: string;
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
  rows: Order[];
};

export function NtosDeliveryBoard() {
  const { data } = useBackend<Data>();

  return (
    <NtosWindow width={520} height={620}>
      <NtosWindow.Content scrollable>
        {data.denied ? (
          <NoticeBox>
            Держите КПК при себе. Для публикации нужна личная карта сотрудника
            станции, для перевозки — регистрация в экипаже лицензированного перевозчика.
          </NoticeBox>
        ) : (
          <Board key={data.ship || data.posts} />
        )}
      </NtosWindow.Content>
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
  const orders = data.rows.filter((order) =>
    tab === 'Архив'
      ? order.archived
      : !order.archived && (tab === 'Мои' ? order.mine : !order.crew),
  );

  return (
    <>
      <Box mb={1}>
        {data.ship ? `Корабль «${data.ship}»` : 'Личные заказы станции'} · Расчёт
        при встрече. КПК деньги не списывает.
      </Box>
      <Tabs>
        {tabs.map((name) => (
          <Tabs.Tab
            key={name}
            selected={tab === name}
            onClick={() => setTab(name)}
          >
            {name}
          </Tabs.Tab>
        ))}
      </Tabs>
      {!!data.error && <NoticeBox danger>{data.error}</NoticeBox>}
      {tab === 'Разместить' ? (
        <Section title="Новый заказ">
          <Box mb={1}>Что доставить и в каком количестве?</Box>
          <TextArea
            fluid
            height="90px"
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
          <Box my={1}>
            Ваше имя и условия сразу появятся на бирже. До трёх активных
            заказов, одна публикация в минуту.
          </Box>
          <Button
            fluid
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
          <Box mb={1} color="label">
            {tab === 'Архив'
              ? 'Последние 15 закрытых заказов'
              : tab === 'Мои'
                ? 'Здесь собраны ваши действующие заказы.'
                : data.ship
                  ? 'До трёх заказов на корабль. Принятые заказы ищите в «Мои».'
                  : 'Свободные заказы. Следите за своими во вкладке «Мои».'}
          </Box>
          {!orders.length && <NoticeBox>Здесь пока нет заказов.</NoticeBox>}
          {orders.map((order) => (
            <Section
              key={order.id}
              title={`№${order.id} · ${order.status} · ${order.posted}`}
              buttons={
                <Box color="good" bold>
                  {order.price ? `${order.price} кр.` : 'По договорённости'}
                </Box>
              }
            >
              <Box style={{ overflowWrap: 'anywhere' }}>
                <Box bold mb={1}>
                  {order.details}
                </Box>
                <Box>Заказчик — {order.customer}</Box>
                <Box>Встреча — {order.meeting}</Box>
                {!!order.crew && <Box>Перевозчик — {order.crew}</Box>}
              </Box>
              {order.actions.map((action) => (
                <Button.Confirm
                  key={action}
                  mt={1}
                  color={action === 'cancel' ? 'bad' : undefined}
                  confirmContent="Подтвердить?"
                  onClick={() => {
                    act(action, { id: order.id, revision: order.revision });
                    setTab(action === 'complete' || action === 'cancel' ? 'Архив' : 'Мои');
                  }}
                >
                  {labels[action]}
                </Button.Confirm>
              ))}
            </Section>
          ))}
        </>
      )}
    </>
  );
}
