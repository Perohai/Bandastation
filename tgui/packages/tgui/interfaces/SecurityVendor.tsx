import { Button, Icon } from 'tgui-core/components';
import { useBackend } from '../backend';
import { Window } from '../layouts';

type Product = {
  id: string;
  name: string;
  cost: number;
  image: string;
};

type Data = {
  products: Product[];
  maxPoints: number;
} & (
  | { status: 'ready'; claimed: string[]; points: number }
  | { status: 'denied' | 'offline' }
);

export function SecurityVendor() {
  const { data, act } = useBackend<Data>();

  function renderProduct({ id, name, cost, image }: Product) {
    if (data.status !== 'ready') {
      return null;
    }
    const claimed = data.claimed.includes(id);
    const tooExpensive = cost > data.points;

    return (
      <Button
        key={id}
        className="SecurityVendor__item"
        disabled={claimed || tooExpensive}
        onClick={() => act('vend', { id })}
        tooltip={tooExpensive ? 'Недостаточно очков' : undefined}
      >
        <span className="SecurityVendor__row">
          <img alt="" src={`data:image/png;base64,${image}`} />
          <span>{name}</span>
          {claimed ? (
            <span className="SecurityVendor__received">
              <Icon name="check" /> Выдано
            </span>
          ) : cost ? (
            <span className="SecurityVendor__price">
              {cost} {cost === 1 ? 'очко' : 'очка'}
            </span>
          ) : (
            <span className="SecurityVendor__take">Взять</span>
          )}
        </span>
      </Button>
    );
  }

  const kit = data.products.filter((product) => !product.cost);
  const extras = data.products.filter((product) => product.cost);

  return (
    <Window width={620} height={506} theme="ss220">
      <Window.Content fitted scrollable className="SecurityVendor">
        <div className="SecurityVendor__header">
          <Icon name="shield-halved" size={1.6} />
          Служба безопасности
        </div>
        {data.status === 'ready' ? (
          <div className="SecurityVendor__body">
            <div className="SecurityVendor__heading">
              Стартовое снаряжение
              <span>
                Выдано {data.claimed.length} из {kit.length}
              </span>
            </div>
            <div className="SecurityVendor__grid">{kit.map(renderProduct)}</div>
            <div className="SecurityVendor__heading">
              Дополнительно
              <span className="SecurityVendor__price">
                <Icon name="coins" /> Очки {data.points} / {data.maxPoints}
              </span>
            </div>
            <div className="SecurityVendor__grid">
              {extras.map(renderProduct)}
            </div>
            <div className="SecurityVendor__note">
              <Icon name="circle-info" /> Каждый стартовый предмет можно взять
              один раз за смену в любом автомате СБ.
            </div>
          </div>
        ) : (
          <div className="SecurityVendor__locked">
            <Icon
              name={data.status === 'denied' ? 'lock' : 'power-off'}
              size={2}
            />
            {data.status === 'denied'
              ? 'Снаряжение доступно только офицерам СБ.'
              : 'Автомат не работает.'}
          </div>
        )}
      </Window.Content>
    </Window>
  );
}
