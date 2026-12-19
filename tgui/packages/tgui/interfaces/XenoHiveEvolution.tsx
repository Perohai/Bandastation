import '../styles/themes/xeno-hive.scss';
import { useState } from 'react';
import { Button, Icon, ProgressBar, Tabs } from 'tgui-core/components';
import type { BooleanLike } from 'tgui-core/react';
import { useBackend } from '../backend';
import { Window } from '../layouts';
import { HiveTree, isComplete } from './XenoHiveEvolution/HiveTree';
import type {
  Upgrade,
  UpgradeDefinition,
  UpgradeState,
} from './XenoHiveEvolution/layoutTree';

type Data = {
  biomass: number;
  territoryTiles: number;
  territoryPending: number;
  territoryBatch: number;
  territoryEarned: number;
  canDebug: BooleanLike;
  debugUsed: BooleanLike;
  broodPoints: number;
  broodCost: number;
  broodPlaces: number;
  broodBlocked: BooleanLike;
  core: BooleanLike;
  packedCore: BooleanLike;
  busy: BooleanLike;
  canPlace: BooleanLike;
  coreInstallCost: number;
  canPack: BooleanLike;
  nodes: UpgradeDefinition[];
  nodeState: Record<string, UpgradeState>;
};

const emptyDefinitions: UpgradeDefinition[] = [];
const amount = new Intl.NumberFormat('ru-RU', { maximumFractionDigits: 1 });

const categories = [
  { name: 'Эволюция', icon: 'dna' },
  { name: 'Биоструктуры', icon: 'seedling' },
  { name: 'Популяция', icon: 'egg' },
  { name: 'Выводок', icon: 'bugs' },
];

function HiveVitals() {
  const { act, data } = useBackend<Data>();
  return (
    <header className="Hive-vitals">
      <div className="Hive-reserve">
        <div className="Hive-biomass">
          <div>
            <span className="Hive-label">Биомасса</span>
            <strong>{amount.format(data.biomass)}</strong>
          </div>
        </div>
        {!!data.canDebug && (
          <Button.Checkbox
            checked={data.debugUsed}
            disabled={data.debugUsed}
            onClick={() => act('debug')}
          >
            Отладка · 99999
          </Button.Checkbox>
        )}
      </div>
      <div className="Hive-metric">
        <div className="Hive-heading">
          <span>
            <Icon name="egg" /> Выводок
          </span>
          <strong>
            {amount.format(data.broodPoints)} / {data.broodCost}
          </strong>
        </div>
        <ProgressBar
          empty
          value={data.broodPoints}
          maxValue={data.broodCost || 1}
        />
        <span>
          Свободных мест в яйцах <b>{data.broodPlaces}</b>
        </span>
      </div>
      <div className="Hive-metric">
        <div className="Hive-heading">
          <span>
            <Icon name="layer-group" /> Территория
          </span>
          <strong>{data.territoryTiles} кл.</strong>
        </div>
        <ProgressBar
          empty
          value={data.territoryPending}
          maxValue={data.territoryBatch || 1}
        />
        <div className="Hive-income">
          <span>
            Выплата{' '}
            <b>
              {data.territoryPending} / {data.territoryBatch}
            </b>
          </span>
          <span>
            Получено{' '}
            <b>
              +{data.territoryEarned} <Icon name="droplet" />
            </b>
          </span>
        </div>
      </div>
      <div className="Hive-core">
        <div className="Hive-heading">
          <span>
            <Icon name="atom" /> Ядро улья
          </span>
          <strong className="Hive-coreStatus" data-online={!!data.core}>
            {data.core
              ? 'Установлено'
              : data.packedCore
                ? 'Свёрнуто'
                : 'Отсутствует'}
          </strong>
        </div>
        {data.core ? (
          <Button
            fluid
            icon="compress"
            disabled={!data.canPack}
            onClick={() => act('pack_core')}
            tooltip="Встаньте рядом с ядром, чтобы свернуть его и перенести на траву. Свободные места в яйцах и очки выводка пропадут."
          >
            Свернуть ядро
          </Button>
        ) : (
          <Button
            fluid
            icon="seedling"
            disabled={!data.canPlace}
            onClick={() => act('place_core')}
            tooltip="Освободите площадку 2×2 на траве перед королевой. Свёрнутое ядро должно быть в руках или рядом на земле."
          >
            {data.packedCore ? 'Развернуть' : 'Установить'} ядро ·{' '}
            {data.coreInstallCost} <Icon name="droplet" />
          </Button>
        )}
      </div>
    </header>
  );
}

function blockedReason(node: Upgrade, data: Data) {
  if (data.busy) {
    return 'Королева занята';
  }
  if (node.requires.some((id) => !data.nodeState?.[id]?.level)) {
    return 'Не выполнены требования';
  }
  if (node.id === 'larva' && !data.core) {
    return 'Сначала установите ядро улья';
  }
  if (node.id === 'larva' && data.broodBlocked) {
    return 'Освободите место для яйца у ядра';
  }
  if (node.cost > data.biomass) {
    const missing = amount.format(node.cost - data.biomass);
    return `Не хватает ${missing} биомассы`;
  }
  if (node.id === 'generator' || node.id === 'hivemind') {
    return 'Проверьте место постройки и лимит';
  }
  return 'Сейчас недоступно';
}

type DetailProps = {
  node: Upgrade;
  upgrades: Map<string, Upgrade>;
  onSelect: (node: Upgrade) => void;
};

function UpgradeDetail({ node, upgrades, onSelect }: DetailProps) {
  const { data, act } = useBackend<Data>();
  const complete = isComplete(node);
  const children = Array.from(upgrades.values()).filter((other) =>
    other.requires.includes(node.id),
  );

  function link(id: string) {
    const other = upgrades.get(id);
    if (!other) {
      return <span key={id}>{id}</span>;
    }
    const external = other.category !== node.category;
    return (
      <button
        key={id}
        type="button"
        className="Hive-relation"
        onClick={() => onSelect(other)}
      >
        <Icon
          name={other.level ? 'circle-check' : other.icon}
          className={other.level ? 'Hive-owned' : undefined}
        />
        <span>
          {other.name}
          {external && <small>{other.category}</small>}
        </span>
        <Icon
          name={external ? 'arrow-up-right-from-square' : 'chevron-right'}
        />
      </button>
    );
  }

  return (
    <aside className="Hive-detail" aria-label="Выбранная технология">
      <div className="Hive-detailBody" key={node.id}>
        <div className="Hive-crest" aria-hidden="true">
          <Icon name={node.icon} />
        </div>
        <div className="Hive-description">
          <div className="Hive-detailHeading">
            <span className="Hive-label">{node.category}</span>
            {node.maxLevel !== 1 && (
              <span>
                {node.maxLevel === null
                  ? `Куплено ${node.level}`
                  : `Уровень ${node.level} / ${node.maxLevel}`}
              </span>
            )}
          </div>
          <h2>{node.name}</h2>
          <p>{node.description}</p>
          {!!node.requires.length && (
            <div className="Hive-relations">
              <h3 className="Hive-label">Требования</h3>
              {node.requires.map(link)}
            </div>
          )}
          {!!children.length && (
            <div className="Hive-relations">
              <h3 className="Hive-label">Следующие улучшения</h3>
              {children.map((child) => link(child.id))}
            </div>
          )}
        </div>
      </div>
      <div className="Hive-detailActions">
        {complete ? (
          <div className="Hive-complete">
            <Icon name="circle-check" /> Изучено
          </div>
        ) : (
          <>
            <div className="Hive-cost">
              <span>
                <Icon name="droplet" /> {node.cost} биомассы
              </span>
              <span>
                <Icon name="clock" /> 5 сек.
              </span>
            </div>
            <Button
              fluid
              icon={
                node.available ? 'dna' : data.busy ? 'hourglass-half' : 'lock'
              }
              disabled={!node.available}
              onClick={() => act('buy', { id: node.id })}
            >
              {node.available ? 'Развить' : blockedReason(node, data)}
            </Button>
          </>
        )}
      </div>
    </aside>
  );
}

export function XenoHiveEvolution() {
  const { data } = useBackend<Data>();
  const definitions = data.nodes ?? emptyDefinitions;
  const upgrades = definitions.map((node) => ({
    ...node,
    ...(data.nodeState?.[node.id] ?? { cost: 0, level: 0, available: false }),
  }));
  const byId = new Map(upgrades.map((node) => [node.id, node]));
  const [category, setCategory] = useState(categories[0].name);
  const firstIn = (name: string) =>
    upgrades.find((node) => node.category === name && node.available) ??
    upgrades.find((node) => node.category === name);
  const [selectedId, setSelectedId] = useState(() => firstIn(category)?.id);
  const selected = (selectedId && byId.get(selectedId)) || firstIn(category);

  function selectNode(node: Upgrade) {
    setSelectedId(node.id);
    setCategory(node.category);
  }

  return (
    <Window width={1220} height={800} title="Эволюция улья" theme="xeno-hive">
      <Window.Content fitted scrollable>
        <div className="Hive-layout">
          <HiveVitals />
          {(!!data.broodBlocked || !!data.busy) && (
            <div className="Hive-alert" role="status">
              <Icon name="circle-info" />
              {!!data.busy && ' Королева занята. '}
              {!!data.broodBlocked &&
                'Рядом с ядром нет места для яиц. Очки выводка сохранятся.'}
            </div>
          )}
          <Tabs fluid>
            {categories.map(({ name, icon }) => (
              <Tabs.Tab
                key={name}
                icon={icon}
                selected={name === category}
                onClick={() => {
                  if (name !== category) {
                    setCategory(name);
                    setSelectedId(firstIn(name)?.id);
                  }
                }}
              >
                {name}
              </Tabs.Tab>
            ))}
          </Tabs>
          <div className="Hive-workspace">
            <HiveTree
              key={category}
              category={category}
              definitions={definitions}
              upgradesById={byId}
              selectedId={selected?.id}
              onSelect={selectNode}
            />
            {selected && (
              <UpgradeDetail
                node={selected}
                upgrades={byId}
                onSelect={selectNode}
              />
            )}
          </div>
          <footer className="Hive-footnote">
            <div>
              <Icon name="clock" /> Движение, урон или потеря сознания прервут
              развитие. Биомасса спишется после завершения.
            </div>
            <div>
              <Icon name="infinity" /> Можно развивать несколько ветвей.
              Улучшения сохраняются при смене королевы, сбросить их нельзя.
            </div>
          </footer>
        </div>
      </Window.Content>
    </Window>
  );
}
