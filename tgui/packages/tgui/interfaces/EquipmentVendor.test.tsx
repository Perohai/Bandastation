import { afterEach, beforeEach, expect, it, spyOn } from 'bun:test';
import { fireEvent, render, screen } from '@testing-library/react';

import * as actions from '../events/act';
import { configAtom, gameDataAtom, resetStore, store } from '../events/store';
import { Vending } from './Vending';

const regularBelt = 'storage-belt-security-full';
const holsterBelt = 'storage-belt-security-holster-full';
const pistol = 'storage-toolbox-guncase-ntcase-pistol-gp9-sec';
const disabler = 'gun-energy-disabler';

const products = [
  {
    path: 'clothing-head-helmet-sec',
    name: 'Шлем охраны',
    short_name: 'Шлем СБ',
    price: 0,
    ref: 'helmet',
    colorable: false,
  },
  {
    path: regularBelt,
    name: 'Пояс охраны',
    short_name: 'Обычный',
    summary: '5 предметов',
    price: 0,
    ref: 'regular-belt',
    colorable: false,
    note: 'Станбатон, наручники, перцовка, вспышка и светошумовая граната.',
  },
  {
    path: holsterBelt,
    name: 'Пояс охраны с кобурой',
    short_name: 'С кобурой',
    summary: 'Только станбатон',
    price: 0,
    ref: 'holster-belt',
    colorable: false,
    note: 'Станбатон заряжен. Оружие выбирается отдельно.',
  },
  {
    path: pistol,
    name: 'Кейс с пистолетом GP-9',
    short_name: 'Пистолет GP-9',
    summary: '2 магазина',
    price: 0,
    ref: 'pistol',
    colorable: false,
    note: 'В кейсе GP-9 и два магазина с резиновыми патронами.',
  },
  {
    path: disabler,
    name: 'Дизейблер',
    summary: 'Энергетический',
    price: 0,
    ref: 'disabler',
    colorable: false,
    note: 'Энергетический дизейблер для нейтрализации цели.',
  },
];

const baseData = {
  all_products_free: true,
  jobDiscount: 0.5,
  categories: { Products: { icon: 'cart-shopping' } },
  product_records: products.map((item) => ({ ...item, category: 'Products' })),
  coin_records: [],
  hidden_records: [],
  extended_inventory: false,
  stock: Object.fromEntries(
    products.map((product) => [product.path, { amount: 3, free: 0 }]),
  ),
  voucher: {
    has_voucher: true,
    remaining: 9,
    total: 9,
  },
  choice_groups: [
    {
      id: 'sidearm',
      title: 'Оружие',
      products: [pistol, disabler],
    },
    {
      id: 'belt',
      title: 'Пояс',
      products: [regularBelt, holsterBelt],
    },
  ],
};

const originalConfig = store.get(configAtom);

beforeEach(() => {
  store.set(configAtom, {
    ...originalConfig,
    interface: { name: 'Vending', layout: 'grid' },
  });
  store.set(gameDataAtom, baseData);
});

afterEach(() => {
  store.set(configAtom, originalConfig);
  resetStore();
});

function click(text: string) {
  fireEvent.click(screen.getByText(text));
}

function confirm(index: number) {
  fireEvent.click(screen.getAllByText('Забрать')[index]);
}

function selected(text: string) {
  return !!screen.getByText(text).closest('.ImageButton--selected');
}

it('shows each pair once before the regular stock, without preselecting it', () => {
  const { container } = render(<Vending />);
  expect(screen.getAllByText('Выберите 1 из 2')).toHaveLength(2);
  expect(container.querySelectorAll('.ImageButton')).toHaveLength(
    products.length,
  );
  expect(container.querySelector('.ImageButton--selected')).toBeNull();
  const stock = screen.getByText('Товары');
  for (const title of ['Оружие', 'Пояс']) {
    expect(
      screen.getByText(title).compareDocumentPosition(stock) & 4,
    ).toBeTruthy();
  }
  expect(screen.getByText('Шлем СБ')).toBeDefined();
  expect(screen.queryByText(products[2].note!)).toBeNull();
});

it('keeps one draft per group and sends only the confirmed ref', () => {
  const sendAct = spyOn(actions, 'sendAct').mockImplementation(() => {});
  try {
    render(<Vending />);
    confirm(0);
    click('Пистолет GP-9');
    click('Обычный');
    click('Дизейблер');
    click('С кобурой');
    expect(selected('Пистолет GP-9')).toBe(false);
    expect(selected('Дизейблер')).toBe(true);
    expect(selected('Обычный')).toBe(false);
    expect(selected('С кобурой')).toBe(true);
    expect(screen.queryByText(products[2].note!)).toBeNull();
    expect(screen.queryByText(products[4].note!)).toBeNull();
    expect(sendAct).not.toHaveBeenCalled();
    confirm(1);
    confirm(1);
    expect(sendAct).toHaveBeenCalledTimes(1);
    expect(sendAct).toHaveBeenLastCalledWith('vend', {
      ref: 'holster-belt',
      premium: false,
    });
    expect(screen.queryByText('Выдано')).toBeNull();
    expect(selected('Дизейблер')).toBe(true);
    confirm(0);
    expect(sendAct).toHaveBeenLastCalledWith('vend', {
      ref: 'disabler',
      premium: false,
    });
  } finally {
    sendAct.mockRestore();
  }
});

it('uses server claims to lock the group and leaves the other group available', () => {
  const sendAct = spyOn(actions, 'sendAct').mockImplementation(() => {});
  try {
    const view = render(<Vending />);
    click('Обычный');
    click('Дизейблер');
    store.set(gameDataAtom, {
      ...baseData,
      voucher: { ...baseData.voucher, remaining: 8 },
      stock: {
        ...baseData.stock,
        [holsterBelt]: { amount: 0, free: 0, claimed: 1 },
        [regularBelt]: { amount: 3, free: 0, unavailable: 1 },
      },
    });
    view.rerender(<Vending />);
    expect(screen.getAllByText('Выдано')).toHaveLength(1);
    expect(screen.getAllByText('Забрать')).toHaveLength(1);
    expect(selected('С кобурой')).toBe(true);
    expect(selected('Обычный')).toBe(false);
    expect(selected('Дизейблер')).toBe(true);
    click('Обычный');
    click('С кобурой');
    expect(sendAct).not.toHaveBeenCalled();
    expect(selected('С кобурой')).toBe(true);
  } finally {
    sendAct.mockRestore();
  }
});

it('rechecks a draft when stock or the voucher changes', () => {
  const sendAct = spyOn(actions, 'sendAct').mockImplementation(() => {});
  try {
    const view = render(<Vending />);
    click('Дизейблер');
    store.set(gameDataAtom, {
      ...baseData,
      stock: { ...baseData.stock, [disabler]: { amount: 0, free: 0 } },
    });
    view.rerender(<Vending />);
    expect(screen.getByText('Нет в наличии')).toBeDefined();
    expect(selected('Дизейблер')).toBe(false);
    confirm(0);
    click('Пистолет GP-9');
    for (const has_voucher of [0, 1]) {
      store.set(gameDataAtom, {
        ...baseData,
        voucher: { has_voucher, remaining: 0, total: 9 },
      });
      view.rerender(<Vending />);
      expect(
        screen.getByText(
          has_voucher
            ? 'Ваучер использован.'
            : 'Нет ваучера — снаряжение недоступно.',
        ),
      ).toBeDefined();
      click('Пистолет GP-9');
      click('С кобурой');
      confirm(0);
      confirm(1);
      click('Шлем СБ');
      expect(sendAct).not.toHaveBeenCalled();
    }
  } finally {
    sendAct.mockRestore();
  }
});

it('vends regular items directly and preserves standard vending without a voucher field', () => {
  const sendAct = spyOn(actions, 'sendAct').mockImplementation(() => {});
  try {
    const view = render(<Vending />);
    click('Шлем СБ');
    expect(sendAct).toHaveBeenLastCalledWith('vend', {
      ref: 'helmet',
      premium: false,
    });
    store.set(gameDataAtom, {
      ...baseData,
      voucher: undefined,
      choice_groups: undefined,
      product_records: [
        { ...baseData.product_records[0], short_name: undefined },
      ],
    });
    view.rerender(<Vending />);
    expect(screen.queryByText('Забрать')).toBeNull();
    expect(screen.getByText('Бесплатно')).toBeDefined();
    click('Шлем охраны');
    expect(sendAct).toHaveBeenCalledTimes(2);
  } finally {
    sendAct.mockRestore();
  }
});

it('respects ordinary paid vendors and keeps premium purchases at full price', () => {
  const sendAct = spyOn(actions, 'sendAct').mockImplementation(() => {});
  try {
    const [helmet, belt] = baseData.product_records;
    store.set(gameDataAtom, {
      ...baseData,
      all_products_free: false,
      voucher: undefined,
      choice_groups: undefined,
      user: { cash: 60, department: 'SEC', job: 'Officer', name: 'Officer' },
      department: 'SEC',
      displayed_currency_name: ' кр.',
      displayed_currency_icon: 'coins',
      product_records: [{ ...helmet, price: 100, short_name: undefined }],
      coin_records: [
        { ...belt, price: 100, premium: 1, short_name: undefined },
      ],
    });
    render(<Vending />);
    expect(screen.getByText('50 кр.')).toBeDefined();
    expect(screen.getByText('100 кр.')).toBeDefined();
    click('Пояс охраны');
    expect(sendAct).not.toHaveBeenCalled();
    click('Шлем охраны');
    expect(sendAct).toHaveBeenCalledTimes(1);
    expect(sendAct).toHaveBeenCalledWith('vend', {
      ref: 'helmet',
      premium: false,
    });
  } finally {
    sendAct.mockRestore();
  }
});
