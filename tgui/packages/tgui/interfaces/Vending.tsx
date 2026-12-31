import { useState } from 'react';
import {
  Box,
  Button,
  Icon,
  ImageButton,
  Input,
  NoticeBox,
  Section,
  Stack,
} from 'tgui-core/components';
import type { BooleanLike } from 'tgui-core/react';
import { capitalizeAll, createSearch } from 'tgui-core/string';

import { useBackend } from '../backend';
import { JOBS_RU } from '../bandastation/ru_jobs';
import { Window } from '../layouts';
import { getLayoutState, LAYOUT, LayoutToggle } from './common/LayoutToggle';

type StockItem = {
  amount: number;
  free: number;
  claimed?: BooleanLike;
  unavailable?: BooleanLike;
};

type VoucherData = {
  has_voucher: BooleanLike;
  remaining: number;
  total: number;
};

type ChoiceGroup = {
  id: string;
  title: string;
  products: string[];
};

type ProductRecord = {
  path: string;
  name: string;
  price: number;
  ref: string;
  category: string;
  colorable: boolean;
  premium?: BooleanLike;
  short_name?: string;
  summary?: string;
  note?: string;
  image?: string;
  icon?: string;
  icon_state?: string;
};

type UserData = {
  name: string;
  cash: number;
  job: string;
  department: string;
  is_captain_card: boolean;
};

type Category = {
  icon: string;
};

type VendingData = {
  all_products_free: boolean;
  ad: string;
  department: string;
  jobDiscount: number;
  displayed_currency_icon: string;
  displayed_currency_name: string;
  product_records: ProductRecord[];
  coin_records: ProductRecord[];
  hidden_records: ProductRecord[];
  user: UserData | null;
  stock: Record<string, StockItem | undefined>;
  choice_groups?: ChoiceGroup[];
  extended_inventory: boolean;
  access: boolean;
  categories: Record<string, Category>;
  voucher?: VoucherData;
};

export const Vending = () => {
  const { data } = useBackend<VendingData>();

  const {
    all_products_free,
    ad,
    product_records = [],
    coin_records = [],
    hidden_records = [],
    categories,
    voucher,
    choice_groups = [],
  } = data;

  const [selectedCategory, setSelectedCategory] = useState(
    Object.keys(categories)[0],
  );

  const [stockSearch, setStockSearch] = useState('');
  const stockSearchFn = createSearch(stockSearch, (item: ProductRecord) =>
    item.short_name ? `${item.name} ${item.short_name}` : item.name,
  );

  let inventory: ProductRecord[] = [...product_records, ...coin_records];
  if (data.extended_inventory) {
    inventory = [...inventory, ...hidden_records];
  }

  // Just in case we still have undefined values in the list
  inventory = inventory.filter((item) => !!item);

  // Keep the whole group together, even when searching the regular inventory.
  const choices = choice_groups
    .map((group) => ({
      ...group,
      products: inventory.filter((item) => group.products.includes(item.path)),
    }))
    .filter((group) => group.products.length);
  if (choices.length) {
    const grouped = new Set(choices.flatMap((group) => group.products));
    inventory = inventory.filter((item) => !grouped.has(item));
  }

  if (stockSearch.length >= 2) {
    inventory = inventory.filter(stockSearchFn);
  }

  const filteredCategories = Object.fromEntries(
    Object.entries(categories).filter(([categoryName]) => {
      return inventory.find((product) => {
        if ('category' in product) {
          return product.category === categoryName;
        } else {
          return false;
        }
      });
    }),
  );

  return (
    <Window width={431} height={voucher ? 585 : 635}>
      <Window.Content scrollable={!!voucher}>
        <Stack fill vertical>
          {!all_products_free && (
            <Stack.Item>
              <UserDetails />
            </Stack.Item>
          )}
          {!!voucher && (
            <Stack.Item>
              <VoucherDetails voucher={voucher} />
            </Stack.Item>
          )}
          {choices.map((group) => (
            <Stack.Item key={group.id}>
              <ProductChoice title={group.title} products={group.products} />
            </Stack.Item>
          ))}
          {!voucher && ad && (
            <Stack.Item>
              <AdSection AdDisplay={ad} />
            </Stack.Item>
          )}
          <Stack.Item grow minHeight={voucher ? 13 : undefined}>
            <ProductDisplay
              inventory={inventory}
              stockSearch={stockSearch}
              setStockSearch={setStockSearch}
              selectedCategory={selectedCategory}
            />
          </Stack.Item>

          {stockSearch.length < 2 &&
            Object.keys(filteredCategories).length > 1 && (
              <Stack.Item>
                <CategorySelector
                  categories={filteredCategories}
                  selectedCategory={selectedCategory!}
                  onSelect={setSelectedCategory}
                />
              </Stack.Item>
            )}
        </Stack>
      </Window.Content>
    </Window>
  );
};

/** Displays the personal equipment voucher balance for voucher-based vendors. */
const VoucherDetails = (props: { voucher: VoucherData }) => {
  const { voucher } = props;

  if (!voucher.has_voucher) {
    return (
      <NoticeBox m={0} color="red">
        <Icon name="ticket" /> Нет ваучера — снаряжение недоступно.
      </NoticeBox>
    );
  }

  return (
    <NoticeBox m={0} color={voucher.remaining > 0 ? 'blue' : 'green'}>
      <Icon name="ticket" />{' '}
      {voucher.remaining > 0
        ? `Ваучер: осталось получить ${voucher.remaining} из ${voucher.total}`
        : 'Ваучер использован.'}
    </NoticeBox>
  );
};

function canClaim(
  voucher: VoucherData | undefined,
  stock: StockItem | undefined,
) {
  return !!(
    voucher?.has_voucher &&
    voucher.remaining > 0 &&
    stock &&
    stock.amount > 0 &&
    !stock.claimed &&
    !stock.unavailable
  );
}

function productImage(product: ProductRecord) {
  return {
    base64: product.image,
    dmIcon: product.icon,
    dmIconState: product.icon_state,
    asset: ['vending32x32', product.path],
  };
}

function ProductChoice(props: { title: string; products: ProductRecord[] }) {
  const { title, products } = props;
  const { act, data } = useBackend<VendingData>();
  const { voucher, stock } = data;
  const [selectedRef, setSelectedRef] = useState<string | null>(null);
  const claimed = products.some((product) => stock[product.path]?.claimed);
  const selected = products.find(
    (product) =>
      product.ref === selectedRef && canClaim(voucher, stock[product.path]),
  );

  function redeem() {
    if (!selected || claimed) return;
    act('vend', { ref: selected.ref, premium: !!selected.premium });
    setSelectedRef(null);
  }

  return (
    <Section
      title={
        <>
          {title}
          {!claimed && (
            <Box
              inline
              ml={1}
              fontSize="0.85em"
              color="label"
              fontWeight="normal"
            >
              {products.length > 1
                ? `Выберите 1 из ${products.length}`
                : 'Доступен один вариант'}
            </Box>
          )}
        </>
      }
      buttons={
        claimed ? (
          <Box color="green" bold>
            Выдано
          </Box>
        ) : (
          <Button disabled={!selected} onClick={redeem}>
            Забрать
          </Button>
        )
      }
    >
      <Stack wrap>
        {products.map((product) => {
          const item = stock[product.path];
          const blocked = item?.unavailable || (claimed && !item?.claimed);
          return (
            <Stack.Item grow basis="13.5em" key={product.path}>
              <ImageButton
                {...productImage(product)}
                fluid
                imageSize={32}
                height="100%"
                title={product.short_name || capitalizeAll(product.name)}
                tooltip={product.note || product.name}
                tooltipPosition="bottom"
                selected={claimed ? item?.claimed : selected === product}
                disabled={claimed || !canClaim(voucher, item)}
                onClick={() => setSelectedRef(product.ref)}
              >
                {blocked
                  ? 'Недоступно'
                  : !item?.claimed && (!item || item.amount <= 0)
                    ? 'Нет в наличии'
                    : product.summary}
              </ImageButton>
            </Stack.Item>
          );
        })}
      </Stack>
      {!claimed && !!selected?.note && (
        <Box mt={0.5} fontSize="0.92em">
          {selected.note}
        </Box>
      )}
    </Section>
  );
}

/** Displays user details if an ID is present and the user is on the station */
export const UserDetails = () => {
  const { data } = useBackend<VendingData>();
  const { user } = data;

  return (
    <NoticeBox m={0} color={user && 'blue'}>
      <Stack align="center">
        <Stack.Item>
          <Icon name="id-card" size={1.5} />
        </Stack.Item>
        <Stack.Item>
          {user
            ? `${user.name || 'Unknown'} | ${JOBS_RU[user.job] || user.job || 'Без работы'}`
            : 'ID-карта не обнаружена! Обратитесь к главе персонала.'}
        </Stack.Item>
      </Stack>
    </NoticeBox>
  );
};

const AdSection = (props: { AdDisplay: string }) => {
  const { AdDisplay } = props;

  return (
    <NoticeBox m={0} color={'yellow'}>
      <Stack align="center">
        <Stack.Item>{AdDisplay}</Stack.Item>
      </Stack>
    </NoticeBox>
  );
};

/** Displays  products in a section, with user balance at top */
const ProductDisplay = (props: {
  inventory: ProductRecord[];
  stockSearch: string;
  setStockSearch: (search: string) => void;
  selectedCategory: string | null;
}) => {
  const { data } = useBackend<VendingData>();
  const { inventory, stockSearch, setStockSearch, selectedCategory } = props;
  const {
    stock,
    all_products_free,
    user,
    displayed_currency_icon,
    displayed_currency_name,
  } = data;
  const [toggleLayout, setToggleLayout] = useState(getLayoutState(LAYOUT.Grid));

  return (
    <Section
      fill
      scrollable
      title="Товары"
      buttons={
        <Stack>
          {!all_products_free && user && (
            <Stack.Item fontSize="16px" color="green">
              {user?.cash || 0}
              {displayed_currency_name}
              <Icon name={displayed_currency_icon} color="gold" />
            </Stack.Item>
          )}
          <Stack.Item>
            <Input
              onChange={setStockSearch}
              expensive
              placeholder="Поиск..."
              value={stockSearch}
            />
          </Stack.Item>
          <LayoutToggle state={toggleLayout} setState={setToggleLayout} />
        </Stack>
      }
    >
      {!!data.voucher && stockSearch.length >= 2 && inventory.length === 0 && (
        <Box color="label">Нет подходящих товаров</Box>
      )}
      {inventory
        .filter((product) => {
          if (!stockSearch && 'category' in product) {
            return product.category === selectedCategory;
          } else {
            return true;
          }
        })
        .map((product) => (
          <Product
            key={product.path}
            fluid={toggleLayout === LAYOUT.List}
            product={product}
            productStock={stock[product.path]}
          />
        ))}
    </Section>
  );
};

type ProductProps = {
  product: ProductRecord;
  productStock?: StockItem;
  fluid: boolean;
};

/**
 * An individual listing for an item.
 */
const Product = (props: ProductProps) => {
  const { act, data } = useBackend<VendingData>();
  const { product, productStock, fluid } = props;
  const { department, jobDiscount, all_products_free, user } = data;

  const colorable = !!product.colorable;
  const free = all_products_free || !!productStock?.free || product.price === 0;
  const claimed = !!productStock?.claimed;
  const unavailable = !!productStock?.unavailable;
  const discount =
    !product.premium &&
    (user?.is_captain_card || department === user?.department);
  const remaining = productStock?.amount ?? 0;
  const redPrice = Math.round(product.price * jobDiscount);
  const disabled =
    (data.voucher
      ? !canClaim(data.voucher, productStock)
      : remaining <= 0 || claimed || unavailable) ||
    (!all_products_free && !user) ||
    (!free && (discount ? redPrice : product.price) > (user?.cash ?? 0));

  const baseProps = {
    ...productImage(product),
    disabled,
    tooltipPosition: 'bottom' as const,
    buttons: colorable && (
      <ProductColorSelect disabled={disabled} product={product} fluid={fluid} />
    ),
    onClick: () => {
      act('vend', {
        ref: product.ref,
        premium: !!product.premium,
      });
    },
  };

  const price = (
    <ProductPrice
      product={product}
      discount={discount}
      free={free}
      claimed={claimed}
      unavailable={unavailable}
      redPrice={redPrice}
      disabled={disabled}
    />
  );

  if (!fluid) {
    return (
      <ImageButton
        {...baseProps}
        tooltip={capitalizeAll(product.name)}
        buttonsAlt={
          <Stack fontSize={0.8}>
            <Stack.Item grow textAlign="left">
              {price}
            </Stack.Item>
            <Stack.Item color="lightgray">x{remaining}</Stack.Item>
          </Stack>
        }
      >
        {product.short_name ? (
          <Box inline fontSize="0.9em">
            {product.short_name}
          </Box>
        ) : (
          capitalizeAll(product.name)
        )}
      </ImageButton>
    );
  }

  return (
    <ImageButton {...baseProps} fluid imageSize={32}>
      <Stack textAlign={'right'} align="center">
        <Stack.Item grow textAlign={'left'}>
          {capitalizeAll(product.name)}
        </Stack.Item>
        <Stack.Item
          width={3.5}
          fontSize={0.8}
          color={'rgba(255, 255, 255, 0.5)'}
        >
          {remaining} ост.
        </Stack.Item>
        <Stack.Item
          width={3.5}
          style={{ marginRight: !colorable ? '32px' : '' }}
        >
          {price}
        </Stack.Item>
      </Stack>
    </ImageButton>
  );
};

/**
 * In the case of customizable items, ie: shoes,
 * this displays a color wheel button that opens another window.
 */

type ProductColorSelectProps = {
  disabled: boolean;
  product: ProductRecord;
  fluid: boolean;
};

const ProductColorSelect = (props: ProductColorSelectProps) => {
  const { act } = useBackend<VendingData>();
  const { disabled, product, fluid } = props;

  return (
    <Button
      width={fluid ? '32px' : '20px'}
      icon={'palette'}
      color={'transparent'}
      tooltip={'Change color'}
      style={disabled ? { pointerEvents: 'none', opacity: 0.5 } : {}}
      onClick={() => act('select_colors', { ref: product.ref })}
    />
  );
};

type ProductPriceProps = {
  discount: boolean;
  free: boolean;
  claimed: boolean;
  unavailable: boolean;
  product: ProductRecord;
  redPrice: number;
  disabled: boolean;
};

/** The main button to purchase an item. */
const ProductPrice = (props: ProductPriceProps) => {
  const { data } = useBackend<VendingData>();
  const { displayed_currency_name } = data;
  const { discount, free, claimed, unavailable, product, redPrice } = props;
  if (claimed) {
    return (
      <Stack.Item fontSize={0.85} color={'green'}>
        Выдано
      </Stack.Item>
    );
  }
  if (unavailable) {
    return (
      <Stack.Item fontSize={0.85} color={'grey'}>
        Занято
      </Stack.Item>
    );
  }
  if (data.voucher) {
    return (
      <Stack.Item fontSize={0.85} color={props.disabled ? 'label' : 'gold'}>
        {props.disabled ? '—' : 'Взять'}
      </Stack.Item>
    );
  }
  let standardPrice = `${product.price}`;
  if (free) {
    standardPrice = 'Бесплатно';
  } else if (discount) {
    standardPrice = `${redPrice}`;
  }
  return (
    <Stack.Item fontSize={0.85} color={'gold'}>
      {standardPrice}
      {!free && displayed_currency_name}
    </Stack.Item>
  );
};

const CATEGORY_COLORS = {
  Контрабанда: 'red',
  Премиум: 'yellow',
};

const CategorySelector = (props: {
  categories: Record<string, Category>;
  selectedCategory: string;
  onSelect: (category: string) => void;
}) => {
  const { categories, selectedCategory, onSelect } = props;

  return (
    <Section>
      {Object.entries(categories).map(([name, category]) => (
        <Button
          key={name}
          selected={name === selectedCategory}
          color={CATEGORY_COLORS[name]}
          icon={category.icon}
          onClick={() => onSelect(name)}
        >
          {name}
        </Button>
      ))}
    </Section>
  );
};
