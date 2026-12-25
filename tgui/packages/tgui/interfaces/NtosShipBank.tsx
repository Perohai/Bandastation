import { useState } from 'react';
import {
  Box,
  Button,
  Icon,
  NoticeBox,
  NumberInput,
  ProgressBar,
  Section,
  Stack,
  Tabs,
} from 'tgui-core/components';
import { useBackend } from '../backend';
import { FreightContent } from '../bandastation/FreightArt';
import { NtosWindow } from '../layouts';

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
  payable: boolean;
  share: number;
  isCaptain: boolean;
  permissions?: string[];
};

type Data = {
  missing?: boolean;
  ship: string;
  share: number;
  personal: number;
  buyer: boolean;
  finance?: { balance: number; debt: number; history: FinanceEntry[] } | null;
  access?: {
    members: CrewMember[];
    canManageAccess: boolean;
    budget: number;
    budgetPercent: number;
  } | null;
};

const operations: Record<string, string> = {
  income: 'Оплата контракта',
  trade: 'Продажа товаров',
  customs: 'Вознаграждение за изъятие контрабанды',
  freight_late: 'Поздняя сдача груза',
  detention_bonus: 'Премия за задержание',
  freight_rating: 'Корректировка тарифа',
  bonus: 'Премия',
  salary: 'Зарплата',
  purchase: 'Закупка',
  deposit: 'Пополнение',
};
const pages = ['Выписка', 'Зарплаты', 'Премии'];
const permissions = {
  FINANCE_VIEW: 'Просмотр',
  PAYROLL: 'Выплаты',
  PURCHASE: 'Торговля',
};
const credits = (value: number) => value.toLocaleString('ru-RU') + ' кр.';

export function NtosShipBank() {
  const { data, act } = useBackend<Data>();
  const [page, setPage] = useState(0);
  const [draftRate, setDraftRate] = useState<number | null>(null);
  const [amount, setAmount] = useState(100);
  const accessMembers = data.access?.members || [];
  const rate = data.access?.budgetPercent ?? 0;
  const proposedRate = draftRate ?? (rate || 5);
  const allocated = accessMembers.reduce(
    (sum, member) => sum + member.share,
    0,
  );
  const balance = data.finance?.balance ?? 0;
  const budget = rate
    ? Math.floor((balance * rate) / 100)
    : (data.access?.budget ?? 0);
  const salary = ({ share, payable }: CrewMember) =>
    payable
      ? Math.floor(
          Math.min(
            (budget * share) / 100,
            (balance * share) / (allocated || 1),
          ),
        )
      : 0;
  const payroll = accessMembers.reduce(
    (sum, member) => sum + salary(member),
    0,
  );

  const deposit = Math.min(amount, data.personal || 0);
  const tabs = data.access?.canManageAccess ? [...pages, 'Доступ'] : pages;
  const selected = data.access && page < tabs.length ? page : 0;
  const debt = data.finance?.debt || 0;
  return (
    <NtosWindow width={720} height={620}>
      <FreightContent page={selected} title="Банк" context={data.ship} ntos>
        {data.missing ? (
          <NoticeBox danger>
            Банк доступен членам экипажа. Проверьте назначение на корабль и
            держите КПК при себе.
          </NoticeBox>
        ) : (
          <>
            <div className="FreightBalance">
              <div>
                {data.finance
                  ? 'Доступно на счёте'
                  : 'Ваша доля от фонда экипажа'}
              </div>
              <strong>
                {data.finance ? credits(balance) : `${data.share}%`}
              </strong>
              <Icon name="wallet" />
            </div>
            {data.access ? (
              <div className="FreightStats">
                <div>
                  Фонд экипажа<strong>{credits(budget)}</strong>
                </div>
                <div>
                  Следующая выплата<strong>{credits(payroll)}</strong>
                </div>
                <div>
                  После выплаты<strong>{credits(balance - payroll)}</strong>
                </div>
              </div>
            ) : (
              <Box color="label" mb={1}>
                <Icon name={data.buyer ? 'unlock' : 'lock'} />{' '}
                {data.buyer ? 'Торговля разрешена' : 'Без права на торговлю'}
              </Box>
            )}
            {!!debt && (
              <NoticeBox danger>
                Долг {credits(debt)}. Ближайшие поступления сначала пойдут на
                погашение.
              </NoticeBox>
            )}
            {!data.finance && (
              <NoticeBox>
                Для просмотра баланса и выписки нужен доступ от командира.
              </NoticeBox>
            )}
            {!!data.access && (
              <Tabs>
                {tabs.map((label, i) => (
                  <Tabs.Tab
                    key={label}
                    selected={selected === i}
                    onClick={() => setPage(i)}
                  >
                    {label}
                  </Tabs.Tab>
                ))}
              </Tabs>
            )}
            {selected === 0 && !!data.finance && (
              <Section title="Пополнение с личного счёта">
                <Stack wrap align="center">
                  <Stack.Item grow>
                    На вашем счёте{' '}
                    <Box inline bold>
                      {credits(data.personal)}
                    </Box>
                  </Stack.Item>
                  {data.personal > 0 && (
                    <Stack.Item>
                      <NumberInput
                        width="9.6667rem"
                        value={deposit}
                        minValue={1}
                        maxValue={data.personal}
                        step={1}
                        unit=" кр."
                        onChange={setAmount}
                      />
                    </Stack.Item>
                  )}
                  <Stack.Item>
                    <Button.Confirm
                      className="FreightPrimary"
                      icon="arrow-up"
                      disabled={!deposit}
                      confirmContent={'Перевести ' + credits(deposit) + '?'}
                      onClick={() => act('deposit', { amount: deposit })}
                    >
                      Пополнить
                    </Button.Confirm>
                  </Stack.Item>
                </Stack>
              </Section>
            )}
            {selected === 0 && !!data.finance && (
              <Section title="История операций">
                {!data.finance.history.length && (
                  <Box color="label" textAlign="center" p={3}>
                    Здесь появятся поступления и расходы корабля.
                  </Box>
                )}
                {data.finance.history.map((entry, i) => {
                  const delta = entry.posted_amount ?? entry.amount;
                  const debtChange =
                    entry.debt_change ?? -(entry.debt_collected || 0);
                  return (
                    <div className="FreightLedger" key={entry.time + '-' + i}>
                      <Box
                        className="FreightLedger__icon"
                        color={delta > 0 ? 'good' : delta < 0 ? 'bad' : 'label'}
                      >
                        <Icon
                          name={
                            delta > 0
                              ? 'arrow-down'
                              : delta < 0
                                ? 'arrow-up'
                                : 'minus'
                          }
                        />
                      </Box>
                      <div className="FreightLedger__body">
                        <Box bold>
                          {operations[entry.type] || entry.type}{' '}
                          {entry.contract &&
                            entry.contract !== operations[entry.type] &&
                            ' · ' + entry.contract}
                        </Box>
                        <Box color="label">
                          {entry.time} · {entry.source} → {entry.destination}
                        </Box>
                        {!!debtChange && (
                          <Box color="orange">
                            Сумма {credits(entry.amount)} · Изменение долга{' '}
                            {credits(debtChange)} · Долг{' '}
                            {credits(entry.debt || 0)}
                          </Box>
                        )}
                        {entry.rating != null && entry.fare != null && (
                          <Box>
                            {entry.rating ? entry.rating + '/5' : 'Без оценки'}{' '}
                            · Тариф {credits(entry.fare)}
                          </Box>
                        )}
                      </div>
                      <div className="FreightLedger__amount">
                        <Box
                          bold
                          color={
                            delta > 0 ? 'good' : delta < 0 ? 'bad' : 'label'
                          }
                        >
                          {delta > 0 ? '+' : ''}
                          {credits(delta)}
                        </Box>
                        <Box color="label">
                          Остаток {credits(entry.balance)}
                        </Box>
                      </div>
                    </div>
                  );
                })}
              </Section>
            )}
            {selected === 1 && (
              <Section title="Зарплата экипажа">
                <Box mb={1}>
                  Каждые 5 минут фонд рассчитывается заново. Выберите сумму или
                  процент от баланса перед выплатой. Пауза сохраняет доли
                  экипажа.
                </Box>
                <Stack wrap mb={1}>
                  {[0, 100, 250, 500, 1000].map((value) => (
                    <Stack.Item key={value}>
                      <Button
                        selected={!rate && budget === value}
                        onClick={() => act('set_payroll', { value })}
                      >
                        {value ? value + ' кр.' : 'Пауза'}
                      </Button>
                    </Stack.Item>
                  ))}
                </Stack>
                <Stack align="center" wrap mb={1}>
                  <Stack.Item>
                    <NumberInput
                      width="7.0833rem"
                      minValue={1}
                      maxValue={100}
                      step={1}
                      unit="%"
                      value={proposedRate}
                      onChange={(value) => setDraftRate(value)}
                    />
                  </Stack.Item>
                  <Stack.Item>
                    <Button.Confirm
                      disabled={rate === proposedRate}
                      confirmContent={`Назначить ${proposedRate}% каждые 5 минут?`}
                      onClick={() => {
                        act('set_payroll', {
                          mode: 'percent',
                          value: proposedRate,
                        });
                        setDraftRate(null);
                      }}
                    >
                      Установить {proposedRate}% от баланса
                    </Button.Confirm>
                  </Stack.Item>
                </Stack>
                <Box bold mb={1}>
                  {rate
                    ? `Фонд — ${rate}% от баланса (${budget} кр.)`
                    : budget
                      ? `Фонд — ${budget} кр.`
                      : 'Выплаты приостановлены'}
                </Box>
                <Box bold mb={1}>
                  Распределено {allocated}% · Свободно {100 - allocated}%
                </Box>
                {budget * allocated > balance * 100 && (
                  <NoticeBox>
                    Средств не хватает. Выплаты уменьшатся пропорционально
                    долям.
                  </NoticeBox>
                )}
                <ProgressBar value={allocated} maxValue={100} mb={2}>
                  {allocated}% фонда
                </ProgressBar>
                {accessMembers.map((member) => (
                  <Stack wrap key={member.id} align="center" mb={1}>
                    <Stack.Item grow>
                      <Box bold>{member.name}</Box>
                      <Box color="label">
                        {member.role} · {member.status}
                      </Box>
                    </Stack.Item>
                    <Stack.Item>
                      <NumberInput
                        width="7.0833rem"
                        value={member.share}
                        minValue={0}
                        maxValue={100 - allocated + member.share}
                        step={1}
                        unit="%"
                        onChange={(value) =>
                          act('set_payroll', { member: member.id, value })
                        }
                      />
                    </Stack.Item>
                    <Stack.Item>
                      <Box width="6.6667rem" textAlign="right">
                        {salary(member)} кр.
                      </Box>
                    </Stack.Item>
                  </Stack>
                ))}
                <Box color="label">
                  Расчёт по текущему балансу. Получатели должны быть живы и
                  числиться в экипаже на момент выплаты. Суммы округляются вниз.
                </Box>
              </Section>
            )}
            {selected === 2 && (
              <Section title="Премии экипажу">
                <Box color="label" mb={1}>
                  Выберите получателя и подтвердите сумму. Деньги поступят на
                  личный счёт.
                </Box>
                {accessMembers.map((member) => (
                  <Stack wrap key={member.id} align="center" mb={1}>
                    <Stack.Item grow>
                      <Box bold>{member.name}</Box>
                      <Box color="label">
                        {member.role} · {member.status}
                      </Box>
                    </Stack.Item>
                    {[100, 250, 500].map((amount) => (
                      <Stack.Item key={amount}>
                        <Button.Confirm
                          disabled={
                            !member.payable ||
                            (data.finance?.balance ?? 0) < amount
                          }
                          confirmContent={`${member.name} · ${amount} кр.?`}
                          onClick={() =>
                            act('pay_bonus', {
                              member: member.id,
                              amount,
                            })
                          }
                        >
                          {amount} кр.
                        </Button.Confirm>
                      </Stack.Item>
                    ))}
                  </Stack>
                ))}
              </Section>
            )}
            {selected === 3 && (
              <Section title="Права экипажа">
                <Box color="label" mb={2}>
                  Просмотр открывает выписку и пополнение. Для зарплат и премий
                  нужны просмотр и выплаты. Торговля разрешает покупки и продажи
                  через счёт корабля.
                </Box>
                {accessMembers
                  .filter((member) => !member.isCaptain)
                  .map((member) => (
                    <Stack wrap key={member.id} mb={1} align="center">
                      <Stack.Item grow>
                        <Box bold>{member.name}</Box>
                        <Box color="label">
                          {member.role} · {member.status}
                        </Box>
                      </Stack.Item>
                      {Object.entries(permissions).map(([key, label]) => {
                        const granted = member.permissions || [];
                        const enabled = granted.includes(key);
                        return (
                          <Stack.Item key={key}>
                            <Button.Checkbox
                              checked={enabled}
                              disabled={
                                key === 'PAYROLL' &&
                                !granted.includes('FINANCE_VIEW')
                              }
                              onClick={() =>
                                act('set_access', {
                                  member: member.id,
                                  permissions: enabled
                                    ? granted.filter(
                                        (p) =>
                                          p !== key &&
                                          !(key === 'FINANCE_VIEW' && p === 'PAYROLL'),
                                      )
                                    : [...granted, key],
                                })
                              }
                            >
                              {label}
                            </Button.Checkbox>
                          </Stack.Item>
                        );
                      })}
                    </Stack>
                  ))}
                {accessMembers.every((m) => m.isCaptain) && (
                  <Box color="label">Других членов экипажа пока нет.</Box>
                )}
              </Section>
            )}
          </>
        )}
      </FreightContent>
    </NtosWindow>
  );
}
