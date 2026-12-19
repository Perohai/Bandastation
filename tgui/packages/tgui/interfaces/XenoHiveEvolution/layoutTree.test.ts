import { expect, test } from 'bun:test';
import { layoutTree, nodeHeight, nodeWidth, type Upgrade } from './layoutTree';

const node = (
  id: string,
  requires: string[] = [],
  category = 'Выводок',
): Upgrade => ({
  id,
  name: id,
  description: '',
  category,
  icon: 'dna',
  cost: 100,
  level: 0,
  maxLevel: 1,
  requires,
  available: false,
});

test('shows only real links across a fork, a join and a category boundary', () => {
  const upgrades = [
    node('root', ['external']),
    node('left', ['root']),
    node('right', ['root']),
    node('join', ['left', 'right']),
    node('tile'),
    node('external', ['private'], 'Биоструктуры'),
    node('private', [], 'Биоструктуры'),
  ];
  const { nodes, links } = layoutTree(upgrades, 'Выводок', 900);
  expect(
    nodes.filter((entry) => entry.external).map((entry) => entry.upgrade.id),
  ).toEqual(['external']);
  expect(links.map((link) => link.key).sort()).toEqual([
    'external:root',
    'left:join',
    'right:join',
    'root:left',
    'root:right',
  ]);

  const position = new Map(nodes.map((entry) => [entry.upgrade.id, entry]));
  expect(position.get('left')!.x).not.toBe(position.get('right')!.x);
  expect(position.get('join')!.y).toBeGreaterThan(position.get('left')!.y);
});

test('wraps independent tiles on narrow canvases without adding links', () => {
  const upgrades = [node('first'), node('second'), node('third')];
  const wide = layoutTree(upgrades, 'Выводок', 900);
  expect(wide.links).toEqual([]);
  expect(wide.nodes[0].y).toBe(wide.nodes[1].y);
  expect(wide.nodes[2].y).toBeGreaterThan(wide.nodes[1].y);

  const narrow = layoutTree(upgrades, 'Выводок', 350);
  expect(narrow.width).toBeLessThan(350);
  expect(narrow.nodes[1].y).toBeGreaterThan(narrow.nodes[0].y);
});

test('fits the four-way evolution fork and the hunter branch at native size', () => {
  const tree = layoutTree(
    [
      node('t1'),
      node('t2', ['t1']),
      node('t3', ['t2']),
      ...['t4', 'crusher', 'boiler', 'ravager'].map((id) => node(id, ['t3'])),
      node('coordination'),
      node('pheromones', ['coordination']),
    ],
    'Выводок',
    879,
    523,
  );

  expect(tree.width).toBeLessThanOrEqual(879);
  expect(tree.height).toBeLessThanOrEqual(523);
  expect(tree.nodes).toHaveLength(9);
  for (const [i, tile] of tree.nodes.entries()) {
    expect(tile.x).toBeGreaterThanOrEqual(0);
    expect(tile.x + nodeWidth).toBeLessThanOrEqual(tree.width);
    expect(tile.y + nodeHeight).toBeLessThanOrEqual(tree.height);
    for (const other of tree.nodes.slice(i + 1)) {
      expect(
        Math.abs(tile.x - other.x) >= nodeWidth ||
          Math.abs(tile.y - other.y) >= nodeHeight,
      ).toBe(true);
    }
  }
});

test('keeps an unobstructed middle lane from the fork through to the join', () => {
  const tree = layoutTree(
    [
      node('root'),
      node('left', ['root']),
      node('right', ['root']),
      node('charge', ['root']),
      node('claw', ['left']),
      node('spit', ['right']),
      node('join', ['charge', 'claw', 'spit']),
    ],
    'Выводок',
    880,
    520,
  );
  const byId = new Map(tree.nodes.map((entry) => [entry.upgrade.id, entry]));
  const middle = byId.get('charge')!;
  expect(middle.x).toBe(byId.get('root')!.x);
  expect(middle.x).toBe(byId.get('join')!.x);
  expect(byId.get('left')!.x + nodeWidth).toBeLessThan(middle.x);
  expect(byId.get('right')!.x).toBeGreaterThan(middle.x + nodeWidth);
});
