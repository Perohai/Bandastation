import type { BooleanLike } from 'tgui-core/react';

type TradeProduct = {
  id: string;
  name: string;
  preview: { icon: string; icon_state: string } | null;
};

export type TradeRequest = TradeProduct & {
  status: 'open' | 'restocking' | 'renewing';
  quantity: number | null;
  unit_reward?: number;
  high_demand?: BooleanLike;
  rate_percent?: number;
  rate_seconds_left?: number;
};

export type TradeOffer = TradeProduct & {
  group: string;
  stock: number;
  price: number;
  description?: string;
  /** Guaranteed units per shipment, keyed by high-demand request ID. */
  matches?: Record<string, number>;
  contents?: { name: string; amount: number }[];
};

export type TradeHub = {
  id: string;
  name: string;
  specialization?: string;
  reputation: number;
  input_problem: string | null;
  output_problem: string | null;
  offers: TradeOffer[];
  requests: TradeRequest[];
};

export type TradeReport = {
  sector: string | null;
  /** Omitted on unchanged partial updates; null explicitly clears the report. */
  hubs?: TradeHub[] | null;
  can_refresh: BooleanLike;
  age_seconds: number | null;
  refresh_seconds: number;
};

export type SortOrder = 'hub' | 'demand' | 'asc' | 'desc';

export type Supplier = { hub: TradeHub; offer: TradeOffer; units: number };

export function suppliersByRequest(hubs: TradeHub[]) {
  const suppliers = new Map<string, Supplier[]>();
  for (const hub of hubs) {
    if (hub.output_problem) continue;
    for (const offer of hub.offers) {
      if (offer.stock <= 0) continue;
      for (const [id, units] of Object.entries(offer.matches ?? {})) {
        if (units <= 0) continue;
        const entries = suppliers.get(id) ?? [];
        entries.push({ hub, offer, units });
        suppliers.set(id, entries);
      }
    }
  }
  for (const entries of suppliers.values()) {
    entries.sort(
      (a, b) =>
        a.offer.price / a.units - b.offer.price / b.units ||
        a.offer.price - b.offer.price,
    );
  }
  return suppliers;
}

type Quote = TradeOffer | TradeRequest;
type ReportRow = { hub: TradeHub; item: Quote };
type ReportGroup = {
  key: string;
  hub?: TradeHub;
  heading?: string;
  rows: ReportRow[];
};

function price({ item }: ReportRow) {
  return 'price' in item ? item.price : (item.rate_percent ?? item.unit_reward);
}

export function reportGroups(
  hubs: TradeHub[],
  offers: boolean,
  query: string,
  sort: SortOrder,
  highOnly = false,
): ReportGroup[] {
  const search = query.trim().toLocaleLowerCase('ru');
  const matches = (text: string) =>
    text.toLocaleLowerCase('ru').includes(search);
  const grouped: ReportGroup[] = [];
  for (const hub of hubs) {
    const all =
      !search || matches(hub.name) || matches(hub.specialization ?? '');
    const items: Quote[] = offers ? hub.offers : hub.requests;
    const rows = items
      .filter(
        (item) =>
          (!highOnly || ('high_demand' in item && !!item.high_demand)) &&
          (all ||
            matches(item.name) ||
            ('group' in item &&
              (matches(item.group) ||
                item.contents?.some((entry) => matches(entry.name))))),
      )
      .map((item) => ({ hub, item }));
    if (rows.length) grouped.push({ key: hub.id, hub, rows });
  }
  if (sort === 'hub') return grouped;

  const premium: ReportRow[] = [];
  const credits: ReportRow[] = [];
  const rates: ReportRow[] = [];
  for (const group of grouped) {
    for (const row of group.rows) {
      if ('rate_percent' in row.item && row.item.rate_percent != null) {
        rates.push(row);
      } else if (
        sort === 'demand' &&
        'high_demand' in row.item &&
        row.item.high_demand
      ) {
        premium.push(row);
      } else {
        credits.push(row);
      }
    }
  }
  function compare(a: ReportRow, b: ReportRow) {
    if (sort === 'demand') {
      const closed = (row: ReportRow) =>
        !!row.hub.input_problem ||
        ('status' in row.item && row.item.status !== 'open');
      const availability = Number(closed(a)) - Number(closed(b));
      if (availability) return availability;
    }
    const left = price(a);
    const right = price(b);
    if (left == null || right == null)
      return Number(left == null) - Number(right == null);
    return sort === 'asc' ? left - right : right - left;
  }
  return [
    {
      key: 'premium',
      heading: 'Высокий спрос',
      rows: premium.sort(compare),
    },
    {
      key: 'credits',
      heading: premium.length
        ? 'Обычный спрос'
        : rates.length
          ? 'Выплата за единицу'
          : undefined,
      rows: credits.sort(compare),
    },
    { key: 'rates', heading: 'Курс от экспорта', rows: rates.sort(compare) },
  ].filter((group) => group.rows.length > 0);
}
