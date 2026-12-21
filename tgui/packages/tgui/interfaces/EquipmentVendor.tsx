import type { ReactNode } from 'react';
import {
  Box,
  Icon,
  ImageButton,
  NoticeBox,
  Section,
  Stack,
} from 'tgui-core/components';
import { capitalizeAll } from 'tgui-core/string';

import { useBackend } from '../backend';
import { Window } from '../layouts';
import { UserDetails } from './Vending';

type StockItem = {
  amount: number;
  free: boolean;
  claimed?: boolean;
  unavailable?: boolean;
};

type VoucherData = {
  has_voucher: boolean;
  remaining: number;
  total: number;
};

type ProductRecord = {
  path: string;
  name: string;
  price: number;
  ref: string;
  colorable: boolean;
  premium?: boolean;
  image?: string;
  icon?: string;
  icon_state?: string;
  note?: string;
};

type ChoiceGroup = {
  id: string;
  title: string;
  hint: string;
  icon: string;
  products: string[];
};

type VendorData = {
  all_products_free: boolean;
  product_records: ProductRecord[];
  coin_records: ProductRecord[];
  hidden_records: ProductRecord[];
  extended_inventory: boolean;
  stock: Record<string, StockItem>;
  voucher?: VoucherData;
  choice_groups?: ChoiceGroup[];
};

type ResolvedChoiceGroup = Omit<ChoiceGroup, 'products'> & {
  products: ProductRecord[];
};

export const EquipmentVendor = () => {
  const { data } = useBackend<VendorData>();
  const {
    all_products_free,
    product_records = [],
    coin_records = [],
    hidden_records = [],
    extended_inventory,
    stock = {},
    voucher,
    choice_groups = [],
  } = data;

  const inventory = [
    ...product_records,
    ...coin_records,
    ...(extended_inventory ? hidden_records : []),
  ].filter(Boolean);
  const productsByPath = new Map(
    inventory.map((product) => [product.path, product]),
  );
  const choicePaths = new Set<string>();
  const resolvedChoices: ResolvedChoiceGroup[] = [];
  for (const group of choice_groups) {
    const products: ProductRecord[] = [];
    for (const path of group.products) {
      const product = productsByPath.get(path);
      if (!product) {
        continue;
      }
      choicePaths.add(path);
      products.push(product);
    }
    if (products.length > 1) {
      resolvedChoices.push({ ...group, products });
    }
  }
  const standardProducts = inventory.filter(
    (product) => !choicePaths.has(product.path),
  );

  return (
    <Window width={700} height={700}>
      <Window.Content scrollable>
        <Stack vertical>
          {!all_products_free && (
            <Stack.Item>
              <UserDetails />
            </Stack.Item>
          )}
          <Stack.Item>
            <VoucherSummary
              voucher={voucher}
              hasChoices={resolvedChoices.length > 0}
            />
          </Stack.Item>
          {standardProducts.length > 0 && (
            <Stack.Item>
              <Section
                title="Стандартное снаряжение"
                buttons={
                  <Box color="label" fontSize="0.85em">
                    По одному предмету каждого типа
                  </Box>
                }
              >
                <CardGrid>
                  {standardProducts.map((product) => (
                    <EquipmentCard
                      key={product.path}
                      product={product}
                      productStock={stock[product.path]}
                      voucher={voucher}
                      actionLabel="Получить"
                    />
                  ))}
                </CardGrid>
              </Section>
            </Stack.Item>
          )}
          {resolvedChoices.map((group) => (
            <Stack.Item key={group.id}>
              <ChoiceSection group={group} stock={stock} voucher={voucher} />
            </Stack.Item>
          ))}
        </Stack>
      </Window.Content>
    </Window>
  );
};

const CardGrid = (props: { children: ReactNode }) => {
  return (
    <Box
      style={{
        display: 'grid',
        gridTemplateColumns: 'repeat(2, minmax(0, 1fr))',
        gridAutoRows: '1fr',
        gap: '0.5em',
        alignItems: 'stretch',
      }}
    >
      {props.children}
    </Box>
  );
};

const VoucherSummary = (props: {
  voucher?: VoucherData;
  hasChoices: boolean;
}) => {
  const { voucher, hasChoices } = props;

  if (!voucher) {
    return null;
  }

  if (!voucher.has_voucher) {
    return (
      <NoticeBox m={0} color="red">
        <Stack align="center">
          <Stack.Item>
            <Icon name="ticket" size={1.5} />
          </Stack.Item>
          <Stack.Item>Нет ваучера — снаряжение недоступно.</Stack.Item>
        </Stack>
      </NoticeBox>
    );
  }

  if (voucher.remaining <= 0) {
    return (
      <NoticeBox m={0} color="green">
        <Icon name="circle-check" mr={1} />
        Ваучер использован — всё снаряжение уже получено.
      </NoticeBox>
    );
  }

  return (
    <NoticeBox m={0} color="blue">
      <Stack align="center">
        <Stack.Item>
          <Icon name="ticket" size={1.5} />
        </Stack.Item>
        <Stack.Item grow>
          <Box bold>
            Ваучер: осталось получить {voucher.remaining} из {voucher.total}
          </Box>
          {!!hasChoices && (
            <Box fontSize="0.85em">
              В блоках «Выбор» можно получить только один вариант из пары.
            </Box>
          )}
        </Stack.Item>
      </Stack>
    </NoticeBox>
  );
};

const ChoiceSection = (props: {
  group: ResolvedChoiceGroup;
  stock: Record<string, StockItem>;
  voucher?: VoucherData;
}) => {
  const { group, stock, voucher } = props;
  const chosen = group.products.find(
    (product) => !!stock[product.path]?.claimed,
  );
  const hasVoucher = !!voucher?.has_voucher;
  const choiceTitle =
    group.products.length === 2
      ? 'ВЫБИРАЕТСЯ ОДНО ИЗ ДВУХ'
      : 'ВЫБИРАЕТСЯ ОДИН ВАРИАНТ';

  return (
    <Section
      title={
        <Box>
          <Icon name={group.icon || 'circle-question'} mr={1} />
          {group.title}
        </Box>
      }
      buttons={
        chosen ? (
          <Box bold color="green">
            ВЫБОР СДЕЛАН
          </Box>
        ) : !hasVoucher ? (
          <Box bold color="label">
            НЕТ ВАУЧЕРА
          </Box>
        ) : undefined
      }
    >
      <Stack vertical>
        <Stack.Item>
          <NoticeBox
            m={0}
            color={chosen ? 'green' : hasVoucher ? 'blue' : 'grey'}
          >
            <Stack vertical align="center">
              <Stack.Item bold fontSize="1.05em">
                {chosen ? 'ВЫБОР СДЕЛАН' : choiceTitle}
              </Stack.Item>
              <Stack.Item textAlign="center" fontSize="0.9em">
                {chosen
                  ? `Получен вариант «${chosen.name}». Второй вариант уже недоступен.`
                  : group.hint}
              </Stack.Item>
            </Stack>
          </NoticeBox>
        </Stack.Item>
        <Stack.Item>
          <CardGrid>
            {group.products.map((product) => (
              <EquipmentCard
                key={product.path}
                product={product}
                productStock={stock[product.path]}
                voucher={voucher}
                actionLabel="Выбрать"
              />
            ))}
          </CardGrid>
        </Stack.Item>
      </Stack>
    </Section>
  );
};

const EquipmentCard = (props: {
  product: ProductRecord;
  productStock?: StockItem;
  voucher?: VoucherData;
  actionLabel: string;
}) => {
  const { act } = useBackend<VendorData>();
  const { product, productStock, voucher, actionLabel } = props;
  const amount = productStock?.amount ?? 0;
  const claimed = !!productStock?.claimed;
  const unavailable = !!productStock?.unavailable;
  const hasVoucher = !!voucher?.has_voucher;
  const disabled = claimed || unavailable || amount <= 0 || !hasVoucher;

  let statusLabel = actionLabel;
  let statusColor = 'yellow';
  let statusIcon = 'hand-pointer';
  if (claimed) {
    statusLabel = 'Выдано';
    statusColor = 'green';
    statusIcon = 'circle-check';
  } else if (unavailable) {
    statusLabel = 'Другой вариант уже выбран';
    statusColor = 'grey';
    statusIcon = 'lock';
  } else if (amount <= 0) {
    statusLabel = 'Нет в наличии';
    statusColor = 'bad';
    statusIcon = 'ban';
  } else if (!hasVoucher) {
    statusLabel = 'Нужен ваучер';
    statusColor = 'grey';
    statusIcon = 'ticket';
  }

  return (
    <ImageButton
      fluid
      imageSize={48}
      asset={['vending32x32', product.path]}
      base64={product.image}
      dmIcon={product.icon}
      dmIconState={product.icon_state}
      fallbackIcon="box-open"
      selected={claimed}
      disabled={disabled}
      title={capitalizeAll(product.name)}
      tooltip={product.note || product.name}
      tooltipPosition="bottom"
      style={{
        height: '100%',
        width: '100%',
        minWidth: 0,
        margin: 0,
      }}
      onClick={() => {
        if (!disabled) {
          act('vend', {
            ref: product.ref,
            premium: !!product.premium,
          });
        }
      }}
    >
      <Stack vertical>
        {!!product.note && (
          <Stack.Item color="label" fontSize="0.85em">
            {product.note}
          </Stack.Item>
        )}
        <Stack.Item mt={product.note ? 0.5 : 0}>
          <Box bold color={statusColor} fontSize="0.85em">
            <Icon name={statusIcon} mr={0.5} />
            {statusLabel}
          </Box>
        </Stack.Item>
      </Stack>
    </ImageButton>
  );
};
