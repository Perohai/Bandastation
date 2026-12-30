import { afterEach, expect, it, spyOn } from 'bun:test';
import { fireEvent, render, screen } from '@testing-library/react';

import * as actions from '../events/act';
import { gameDataAtom, resetStore, store } from '../events/store';
import { EquipmentVendor } from './EquipmentVendor';

const regularBelt = 'storage-belt-security-full';
const holsterBelt = 'storage-belt-security-holster-full';
const pistol = 'storage-toolbox-guncase-ntcase-pistol-gp9-sec';
const disabler = 'gun-energy-disabler';

const products = [
  {
    path: 'clothing-head-helmet-sec',
    name: 'Шлем охраны',
    price: 0,
    ref: 'helmet',
    colorable: false,
  },
  {
    path: regularBelt,
    name: 'Пояс охраны',
    price: 0,
    ref: 'regular-belt',
    colorable: false,
    note: 'Полный комплект: перцовый баллон, наручники, светошумовая граната, вспышка и станбатон.',
  },
  {
    path: holsterBelt,
    name: 'Пояс охраны с кобурой',
    price: 0,
    ref: 'holster-belt',
    colorable: false,
    note: 'В базовом комплекте только заряженный станбатон. Оружие выбирается отдельно.',
  },
  {
    path: pistol,
    name: 'Кейс с пистолетом GP-9',
    price: 0,
    ref: 'pistol',
    colorable: false,
    note: 'Пистолет GP-9 и два магазина с резиновыми патронами.',
  },
  {
    path: disabler,
    name: 'Дизейблер',
    price: 0,
    ref: 'disabler',
    colorable: false,
    note: 'Энергетический дизейблер для нейтрализации цели.',
  },
];

const baseData = {
  all_products_free: true,
  product_records: products,
  coin_records: [],
  hidden_records: [],
  extended_inventory: false,
  stock: Object.fromEntries(
    products.map((product) => [product.path, { amount: 3, free: false }]),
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
      hint: 'Пистолет GP-9 или дизейблер — только один вариант на ваучер.',
      icon: 'gun',
      products: [pistol, disabler],
    },
    {
      id: 'belt',
      title: 'Пояс',
      hint: 'Обычный пояс или пояс с кобурой — только один вариант на ваучер.',
      icon: 'shield',
      products: [regularBelt, holsterBelt],
    },
  ],
};

afterEach(resetStore);

it('places standard equipment above equal-sized choice cards without a yellow prompt', () => {
  store.set(gameDataAtom, baseData);
  const { container } = render(<EquipmentVendor />);

  expect(screen.getAllByText('ВЫБИРАЕТСЯ ОДНО ИЗ ДВУХ')).toHaveLength(2);
  const standard = screen.getByText('Стандартное снаряжение');
  const weapon = screen.getByText('Оружие');
  const belt = screen.getByText('Пояс');
  expect(standard.compareDocumentPosition(weapon) & 4).toBeTruthy();
  expect(standard.compareDocumentPosition(belt) & 4).toBeTruthy();
  expect(screen.queryByText('НУЖНО ВЫБРАТЬ')).toBeNull();
  expect(screen.getByText('Шлем охраны')).toBeDefined();
  expect(
    screen.getByText(
      'В базовом комплекте только заряженный станбатон. Оружие выбирается отдельно.',
    ),
  ).toBeDefined();

  const cards = Array.from(
    container.querySelectorAll<HTMLElement>('.ImageButton'),
  );
  expect(cards).toHaveLength(products.length);
  for (const card of cards) {
    expect(card.style.height).toBe('100%');
    expect(card.style.width).toBe('100%');
    expect(card.parentElement?.style.display).toBe('grid');
  }
});

it('sends the chosen belt ref and locks the alternate option afterwards', () => {
  const sendAct = spyOn(actions, 'sendAct').mockImplementation(() => {});
  try {
    store.set(gameDataAtom, baseData);
    const view = render(<EquipmentVendor />);

    fireEvent.click(screen.getByText('Пояс охраны с кобурой'));
    expect(sendAct).toHaveBeenLastCalledWith('vend', {
      ref: 'holster-belt',
      premium: false,
    });

    store.set(gameDataAtom, {
      ...baseData,
      voucher: {
        has_voucher: true,
        remaining: 8,
        total: 9,
      },
      stock: {
        ...baseData.stock,
        [holsterBelt]: { amount: 2, free: false, claimed: true },
        [regularBelt]: { amount: 3, free: false, unavailable: true },
      },
    });
    view.rerender(<EquipmentVendor />);

    expect(screen.getAllByText('ВЫБОР СДЕЛАН')).toHaveLength(1);
    expect(
      screen.getByText('Получен вариант «Пояс охраны с кобурой».'),
    ).toBeDefined();
    expect(screen.queryByText('Другой вариант уже выбран')).toBeNull();
    expect(
      screen.getByText('Пояс охраны').closest('.ImageButton--disabled'),
    ).not.toBeNull();

    sendAct.mockClear();
    fireEvent.click(screen.getByText('Пояс охраны'));
    expect(sendAct).not.toHaveBeenCalled();
  } finally {
    sendAct.mockRestore();
  }
});

it('shows the missing-voucher state without allowing a claim', () => {
  const sendAct = spyOn(actions, 'sendAct').mockImplementation(() => {});
  try {
    store.set(gameDataAtom, {
      ...baseData,
      voucher: {
        has_voucher: false,
        remaining: 0,
        total: 9,
      },
    });
    render(<EquipmentVendor />);

    expect(
      screen.getByText('Нет ваучера — снаряжение недоступно.'),
    ).toBeDefined();
    expect(screen.queryAllByText('НЕТ ВАУЧЕРА')).toHaveLength(0);
    fireEvent.click(screen.getByText('Дизейблер'));
    expect(sendAct).not.toHaveBeenCalled();
  } finally {
    sendAct.mockRestore();
  }
});
