import { useMemo, useRef, useState } from 'react';
import {
  Box,
  Button,
  Input,
  Section,
  Stack,
  Table,
} from 'tgui-core/components';
import { useBackend } from '../../backend';
import { type CommandData, taskStates } from './data';
import { Credits, EntrySelect } from './Fields';

const operationNames: Record<string, string> = {
  opening: 'Начальный баланс',
  grant: 'Грант',
  trade: 'Торговые поступления',
  trade_bonus: 'Торговая надбавка',
  contract: 'Экспедиционный контракт',
  transfer: 'Перевод',
  bonus: 'Премия',
  salary: 'Зарплата',
  admin: 'Корректировка баланса',
  expense: 'Списание',
  income: 'Поступление',
  purchase: 'Закупка',
  refund: 'Возврат',
  reserve: 'Резервирование',
  release: 'Освобождение резерва',
  task: 'Поручение',
  order: 'Заявка',
  freeze: 'Блокировка планшета',
  unfreeze: 'Разблокировка планшета',
};

const operationName = (type: string) =>
  operationNames[type] ?? taskStates[type]?.[0] ?? type;

const operationReference = (entry: CommandData['history'][number]) =>
  entry.reference ?? (entry.type === 'purchase' ? entry.id : undefined);

const pageSize = 50;

export function History(props: {
  reference?: string;
  openTask: (reference: string) => void;
  openOrder: (reference: string) => void;
}) {
  const { data } = useBackend<CommandData>();
  const { budgets = [], orders = [], tasks = [] } = data;
  const history = useMemo(
    () =>
      [...(data.history ?? []), ...tasks.flatMap((task) => task.history ?? [])]
        .reverse()
        .sort((left, right) => right.time.localeCompare(left.time)),
    [data.history, tasks],
  );
  const [filters, setFilters] = useState({
    type: '',
    account: '',
    since: '',
    query: '',
  });
  const { type, account, since, query } = filters;
  const [reference, setReference] = useState(props.reference);
  const [page, setPage] = useState(0);
  const [filtersOpen, setFiltersOpen] = useState(false);
  const pageStart = useRef<HTMLDivElement>(null);
  const types = useMemo(
    () =>
      [...new Set(history.map((entry) => entry.type))].map((id) => ({
        id,
        name: operationName(id),
      })),
    [history],
  );
  const accountFilter =
    history.some((entry) => entry.account) && budgets.length > 0;
  const timeValid = !since || /^([01]\d|2[0-3]):[0-5]\d$/.test(since);
  const filtered = useMemo(() => {
    const search = query.trim().toLowerCase();
    return history.filter(
      (entry) =>
        (!type || entry.type === type) &&
        (!account || !accountFilter || entry.account === account) &&
        (!reference || operationReference(entry) === reference) &&
        (!timeValid || !since || entry.time >= since) &&
        (!search ||
          [
            entry.reason,
            entry.actor,
            entry.from,
            entry.to,
            entry.reference,
            entry.id,
            operationName(entry.type),
            operationReference(entry) && `№${operationReference(entry)}`,
          ]
            .join(' ')
            .toLowerCase()
            .includes(search)),
    );
  }, [
    history,
    query,
    type,
    account,
    accountFilter,
    reference,
    timeValid,
    since,
  ]);
  const lastPage = Math.max(0, Math.ceil(filtered.length / pageSize) - 1);
  const currentPage = Math.min(page, lastPage);
  const first = currentPage * pageSize;
  const visible = filtered.slice(first, first + pageSize);
  const showMoney = useMemo(
    () =>
      filtered.some((entry) => entry.amount != null || entry.balance != null),
    [filtered],
  );
  const activeFilters = [type, account, since].filter(Boolean).length;
  const links = useMemo(
    () => ({
      orders: new Set(orders.map((order) => order.groupId ?? order.id)),
      tasks: new Set(tasks.map((task) => task.id)),
    }),
    [orders, tasks],
  );

  function updateFilter(key: keyof typeof filters, value: string) {
    setFilters((previous) => ({ ...previous, [key]: value }));
    setPage(0);
  }

  function changePage(next: number) {
    setPage(next);
    pageStart.current?.scrollIntoView({ block: 'nearest' });
  }

  const pagination = lastPage > 0 && (
    <Stack align="center" justify="space-between" my={0.75}>
      <Stack.Item color="label">
        Записи {first + 1}–{first + visible.length} из {filtered.length}
      </Stack.Item>
      <Stack.Item>
        <Button
          icon="chevron-left"
          disabled={currentPage === 0}
          onClick={() => changePage(currentPage - 1)}
        >
          Назад
        </Button>
        <Button
          icon="chevron-right"
          iconPosition="right"
          disabled={currentPage === lastPage}
          onClick={() => changePage(currentPage + 1)}
        >
          Далее
        </Button>
      </Stack.Item>
    </Stack>
  );

  return (
    <Section
      title={reference ? `Журнал заявки №${reference}` : 'Журнал смены'}
      buttons={
        reference && (
          <>
            <Button
              icon="arrow-left"
              onClick={() => props.openOrder(reference)}
            >
              К заявке
            </Button>
            <Button
              color="transparent"
              onClick={() => {
                setReference(undefined);
                setPage(0);
              }}
            >
              Весь журнал
            </Button>
          </>
        )
      }
    >
      {!reference && history.length > 0 && (
        <>
          <div className="CommandTabletRecords__target">
            <Input
              fluid
              value={query}
              aria-label="Поиск по журналу"
              aria-description="Операция, участник, основание или номер"
              onChange={(value) => updateFilter('query', value)}
              placeholder="Поиск по журналу"
            />
            <Button
              icon="sliders"
              selected={filtersOpen}
              aria-expanded={filtersOpen}
              onClick={() => setFiltersOpen(!filtersOpen)}
            >
              Фильтры{activeFilters > 0 && ` · ${activeFilters}`}
            </Button>
          </div>
          {filtersOpen && (
            <div className="CommandTabletRecords__filters">
              <div>
                <Box color="label" mb={0.25}>
                  Вид записи
                </Box>
                <EntrySelect
                  options={[{ id: '', name: 'Все записи' }, ...types]}
                  value={type}
                  onChange={(value) => updateFilter('type', value)}
                  placeholder="Все записи"
                />
              </div>
              {accountFilter && (
                <div>
                  <Box color="label" mb={0.25}>
                    Счёт
                  </Box>
                  <EntrySelect
                    options={[{ id: '', name: 'Все счета' }, ...budgets]}
                    value={account}
                    onChange={(value) => updateFilter('account', value)}
                    placeholder="Все счета"
                  />
                </div>
              )}
              <div>
                <Box color="label" mb={0.25}>
                  Начиная с
                </Box>
                <Input
                  fluid
                  value={since}
                  aria-label="Начиная с указанного времени"
                  maxLength={5}
                  onChange={(value) => updateFilter('since', value)}
                  placeholder="ЧЧ:ММ"
                />
                {!timeValid && (
                  <Box color="average" mt={0.25}>
                    Введите время в формате ЧЧ:ММ.
                  </Box>
                )}
              </div>
            </div>
          )}
          {(activeFilters > 0 || query) && (
            <Box mt={0.5} color="label">
              {filtered.length} из {history.length}
              <Button
                color="transparent"
                ml={0.5}
                icon="xmark"
                onClick={() => {
                  setFilters({ type: '', account: '', since: '', query: '' });
                  setPage(0);
                }}
              >
                Сбросить
              </Button>
            </Box>
          )}
        </>
      )}
      {pagination && <div ref={pageStart}>{pagination}</div>}
      {!filtered.length ? (
        <Box color="label" mt={history.length ? 1 : 0}>
          {reference
            ? 'У этой заявки пока нет записей.'
            : history.length
              ? 'Записей по этим условиям нет.'
              : 'Записей за смену пока нет.'}
        </Box>
      ) : (
        <Table mt={1} className="CommandTabletRecords__history">
          <Table.Row header>
            <Table.Cell header color="label" pb={0.75}>
              Время
            </Table.Cell>
            <Table.Cell header color="label" pb={0.75}>
              Операция
            </Table.Cell>
            {showMoney && (
              <Table.Cell
                header
                className="CommandTabletRecords__moneyHeader"
                color="label"
                pb={0.75}
                textAlign="right"
              >
                Сумма
              </Table.Cell>
            )}
            {showMoney && (
              <Table.Cell
                header
                className="CommandTabletRecords__moneyHeader"
                color="label"
                pb={0.75}
                textAlign="right"
              >
                Остаток
              </Table.Cell>
            )}
          </Table.Row>
          {visible.map((entry, index) => {
            const entryReference = !reference && operationReference(entry);
            const link =
              entryReference &&
              (links.orders.has(entryReference)
                ? props.openOrder
                : links.tasks.has(entryReference) && props.openTask);
            return (
              <Table.Row
                key={`${entry.id ?? ''}:${entry.account ?? ''}:${index}`}
                className="candystripe"
              >
                <Table.Cell collapsing color="label">
                  {entry.time}
                </Table.Cell>
                <Table.Cell className="CommandTabletRecords__event">
                  <div className="CommandTabletRecords__eventTitle">
                    <strong>{operationName(entry.type)}</strong>
                    {entryReference &&
                      (link ? (
                        <Button
                          compact
                          color="transparent"
                          onClick={() => link(entryReference)}
                        >
                          {links.orders.has(entryReference)
                            ? 'Заявка'
                            : 'Поручение'}{' '}
                          №{entryReference}
                        </Button>
                      ) : (
                        <Box color="label">{entryReference}</Box>
                      ))}
                  </div>
                  {!!entry.reason && <Box>{entry.reason}</Box>}
                  {(entry.actor || entry.from || entry.to) && (
                    <Stack wrap="wrap" color="label">
                      {entry.actor && <Stack.Item>{entry.actor}</Stack.Item>}
                      {(entry.from || entry.to) && (
                        <Stack.Item>
                          {[entry.from, entry.to].filter(Boolean).join(' → ')}
                        </Stack.Item>
                      )}
                    </Stack>
                  )}
                </Table.Cell>
                {showMoney && (
                  <Table.Cell
                    collapsing
                    className={
                      entry.amount == null
                        ? 'CommandTabletRecords__emptyMoney'
                        : 'CommandTabletRecords__money'
                    }
                    color={
                      entry.amount != null && entry.amount > 0
                        ? 'good'
                        : undefined
                    }
                  >
                    {entry.amount != null && (
                      <>
                        <span className="CommandTabletRecords__moneyLabel">
                          Сумма
                        </span>
                        <Credits value={entry.amount} signed />
                      </>
                    )}
                  </Table.Cell>
                )}
                {showMoney && (
                  <Table.Cell
                    collapsing
                    className={
                      entry.balance == null
                        ? 'CommandTabletRecords__emptyMoney'
                        : 'CommandTabletRecords__money'
                    }
                  >
                    {entry.balance != null && (
                      <>
                        <span className="CommandTabletRecords__moneyLabel">
                          Остаток
                        </span>
                        <Credits value={entry.balance} />
                      </>
                    )}
                  </Table.Cell>
                )}
              </Table.Row>
            );
          })}
        </Table>
      )}
      {pagination}
    </Section>
  );
}
