import { expect, it } from 'bun:test';
import {
  reportGroups,
  type SortOrder,
  suppliersByRequest,
  type TradeHub,
} from './report';

it('ranks payouts across hubs within each unit and restores catalogue order', () => {
  const hub = {
    reputation: 50,
    input_problem: null,
    output_problem: null,
    offers: [],
  };
  const open = { status: 'open', quantity: null, preview: null } as const;
  const hubs: TradeHub[] = [
    {
      ...hub,
      id: 'dock',
      name: 'Dock',
      requests: [
        { ...open, id: 'ore', name: 'Ore', unit_reward: 250 },
        { ...open, id: 'relic', name: 'Relic', rate_percent: 0 },
      ],
    },
    {
      ...hub,
      id: 'yard',
      name: 'Yard',
      requests: [
        { ...open, id: 'salvage', name: 'Salvage', rate_percent: 80 },
        { ...open, id: 'scrap', name: 'Scrap', unit_reward: 0 },
      ],
    },
  ];
  function rowIds(sort: SortOrder) {
    return reportGroups(hubs, false, '', sort).map(({ rows }) =>
      rows.map(({ item }) => item.id),
    );
  }
  expect(rowIds('asc')).toEqual([
    ['scrap', 'ore'],
    ['relic', 'salvage'],
  ]);
  expect(rowIds('desc')).toEqual([
    ['ore', 'scrap'],
    ['salvage', 'relic'],
  ]);
  expect(rowIds('hub')).toEqual([
    ['ore', 'relic'],
    ['salvage', 'scrap'],
  ]);
});

it('puts open premium requests first and filters demand without mixing in export rates', () => {
  const item = {
    preview: null,
    name: 'Glass',
    status: 'open',
    quantity: 5,
    high_demand: 1,
  } as const;
  const hub: TradeHub = {
    id: 'dock',
    name: 'Dock',
    reputation: 50,
    input_problem: null,
    output_problem: null,
    offers: [],
    requests: [
      { ...item, id: 'standard', high_demand: 0, unit_reward: 500 },
      { ...item, id: 'pending', status: 'renewing', unit_reward: 250 },
      { ...item, id: 'open', unit_reward: 40 },
      {
        id: 'export',
        preview: null,
        name: 'Ore',
        status: 'open',
        quantity: null,
        rate_percent: 85,
      },
    ],
  };
  const yard = {
    ...hub,
    id: 'yard',
    name: 'Yard',
    requests: [{ ...item, id: 'higher', unit_reward: 60 }],
  };
  const groups = reportGroups([hub, yard], false, '', 'demand');
  expect(groups.map((group) => group.rows.map((row) => row.item.id))).toEqual([
    ['higher', 'open', 'pending'],
    ['standard'],
    ['export'],
  ]);
  expect(
    reportGroups([hub, yard], false, 'dock', 'hub', true)[0].rows.map(
      (row) => row.item.id,
    ),
  ).toEqual(['pending', 'open']);
});

it('compares available shipments by cost per matching unit, not by pack name or total', () => {
  const pack = {
    preview: null,
    name: 'Kit',
    group: 'Supplies',
    price: 100,
    stock: 2,
    matches: { glass: 5 },
  };
  const hub: TradeHub = {
    id: 'dock',
    name: 'Dock',
    reputation: 50,
    input_problem: null,
    output_problem: null,
    requests: [],
    offers: [
      { ...pack, id: 'small', contents: [{ name: 'Glass', amount: 5 }] },
      { ...pack, id: 'empty', stock: 0 },
      { ...pack, id: 'unknown', name: 'Glass', matches: {} },
    ],
  };
  const yard = {
    ...hub,
    id: 'yard',
    offers: [{ ...pack, id: 'bulk', price: 150, matches: { glass: 10 } }],
  };
  const closed = { ...hub, id: 'closed', output_problem: 'Offline' };
  const sources = suppliersByRequest([hub, closed, yard]).get('glass');
  expect(sources?.map((source) => source.offer.id)).toEqual(['bulk', 'small']);
  expect(
    reportGroups([hub], true, 'glass', 'hub')[0].rows.map((row) => row.item.id),
  ).toEqual(['small', 'unknown']);
});
