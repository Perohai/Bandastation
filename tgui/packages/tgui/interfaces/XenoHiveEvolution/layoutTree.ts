import type { BooleanLike } from 'tgui-core/react';

export type UpgradeDefinition = {
  id: string;
  name: string;
  description: string;
  category: string;
  icon: string;
  maxLevel: number | null;
  requires: string[];
};

export type UpgradeState = {
  cost: number;
  level: number;
  available: BooleanLike;
};

export type Upgrade = UpgradeDefinition & UpgradeState;

export const nodeWidth = 198;
export const nodeHeight = 74;
const columnGap = 16;
const minRowGap = 30;
const padding = 14;
const column = nodeWidth + columnGap;

type TreeNode = {
  upgrade: UpgradeDefinition;
  external: boolean;
  x: number;
  y: number;
};

export function layoutTree(
  upgrades: UpgradeDefinition[],
  category: string,
  viewportWidth: number,
  viewportHeight = 0,
) {
  const byId = new Map(upgrades.map((upgrade) => [upgrade.id, upgrade]));
  const visible = upgrades.filter((upgrade) => upgrade.category === category);
  const parents = new Map<string, string[]>();
  const children = new Map<string, string[]>();
  for (const upgrade of visible) {
    parents.set(
      upgrade.id,
      upgrade.requires.filter((id) => byId.has(id)),
    );
    for (const id of parents.get(upgrade.id) ?? []) {
      const dependents = children.get(id) ?? [];
      dependents.push(upgrade.id);
      children.set(id, dependents);
    }
  }

  const branching = [...parents.values(), ...children.values()].some(
    (links) => links.length > 1,
  );
  const layoutWidth = branching
    ? 4 * column - columnGap
    : Math.min(viewportWidth - 2 * padding, 2 * column - columnGap);
  const connected = (id: string) =>
    Number(!!parents.get(id)?.length || children.has(id));
  visible.sort((a, b) => connected(a.id) - connected(b.id));

  const nodes: TreeNode[] = [];
  const links: {
    path: string;
    sourceId: string;
    targetId: string;
    key: string;
  }[] = [];
  const remaining = new Set(visible.map(({ id }) => id));
  const rowEnds: number[] = [];
  const placed = new Map<string, TreeNode>();
  const layers: TreeNode[][] = [];
  let width = 0;

  for (const upgrade of visible) {
    if (!remaining.has(upgrade.id)) {
      continue;
    }

    const group = new Set([upgrade.id]);
    for (const id of group) {
      remaining.delete(id);
      for (const neighbor of [
        ...(parents.get(id) ?? []),
        ...(children.get(id) ?? []),
      ]) {
        group.add(neighbor);
      }
    }

    // Rank by prerequisites, then align shorter paths before their shared unlock.
    const ranks = new Map<string, number>();
    const pending = new Set(group);
    while (pending.size) {
      const size = pending.size;
      for (const id of pending) {
        const required = parents.get(id) ?? [];
        if (required.every((parent) => ranks.has(parent))) {
          ranks.set(
            id,
            Math.max(0, ...required.map((parent) => ranks.get(parent)! + 1)),
          );
          pending.delete(id);
        }
      }
      if (pending.size === size) {
        break;
      }
    }
    for (const id of [...ranks.keys()].reverse()) {
      const dependents = children.get(id) ?? [];
      if (
        parents.get(id)?.length &&
        dependents.length &&
        dependents.every((child) => ranks.has(child))
      ) {
        ranks.set(
          id,
          Math.min(...dependents.map((child) => ranks.get(child)! - 1)),
        );
      }
    }

    const rows: string[][] = [];
    for (const id of group) {
      const rank = ranks.get(id) ?? 0;
      rows[rank] ??= [];
      rows[rank].push(id);
    }
    const columns = Math.max(...rows.map((row) => row.length));
    const groupWidth = columns * column - columnGap;
    // Short independent branches can sit beside a trunk, above its wider fork.
    let firstRow = 0;
    let offset = 0;
    for (; firstRow < rowEnds.length; firstRow++) {
      offset = Math.max(...rowEnds.slice(firstRow, firstRow + rows.length));
      if (offset + groupWidth <= layoutWidth) {
        break;
      }
      offset = 0;
    }
    const left = padding + offset;

    rows.forEach((row, rank) => {
      layers[firstRow + rank] ??= [];
      const center = (id: string) => {
        const sources = (parents.get(id) ?? [])
          .map((parent) => placed.get(parent))
          .filter((node) => node !== undefined);
        return sources.length
          ? sources.reduce((sum, node) => sum + node.x, 0) / sources.length
          : left + (groupWidth - nodeWidth) / 2;
      };
      row.sort((a, b) => center(a) - center(b));
      row.forEach((id, index) => {
        const item = byId.get(id)!;
        const node = {
          upgrade: item,
          external: item.category !== category,
          x:
            left +
            (groupWidth - nodeWidth) *
              (row.length > 1 ? index / (row.length - 1) : 0.5),
          y: 0,
        };
        placed.set(id, node);
        layers[firstRow + rank].push(node);
        nodes.push(node);
      });
      // Leave a full column for each node and its incoming links.
      const narrow = row.length === 1 && (rows[rank - 1]?.length ?? 1) === 1;
      const used = narrow
        ? Math.ceil((columns + 1) / 2) * column
        : groupWidth + columnGap;
      rowEnds[firstRow + rank] = offset + used;
    });

    width = Math.max(width, left + groupWidth + padding);
  }

  if (!nodes.length) {
    return { nodes, links, width: 0, height: 0 };
  }

  // Centre sparse rows, leaving room for taller trees without shrinking labels.
  const freeHeight = viewportHeight - 2 * padding - layers.length * nodeHeight;
  const rowGap = Math.max(
    minRowGap,
    Math.min(62, Math.floor(freeHeight / (layers.length + 1))),
  );
  const height = layers.length * (nodeHeight + rowGap) - rowGap + 2 * padding;
  layers.forEach((layer, index) => {
    const left = layer[0].x;
    const right = layer[layer.length - 1].x + nodeWidth;
    const shift = Math.round((width - left - right) / 2);
    for (const node of layer) {
      node.x += shift;
      node.y = padding + index * (nodeHeight + rowGap);
    }
  });

  // Route a long link outside the graph only when it would cross a node.
  let lane = width;
  for (const [id, target] of placed) {
    for (const parent of parents.get(id) ?? []) {
      const source = placed.get(parent)!;
      const startX = source.x + nodeWidth / 2;
      const endX = target.x + nodeWidth / 2;
      const startY = source.y + nodeHeight;
      const endY = target.y;
      if (startY >= endY) {
        continue;
      }
      let path = `M ${startX} ${startY}`;
      const clearVerticalPath =
        startX === endX &&
        !nodes.some(
          (node) =>
            node.y > source.y &&
            node.y < target.y &&
            node.x - 4 < startX &&
            startX < node.x + nodeWidth + 4,
        );
      if (endY - startY > rowGap && !clearVerticalPath) {
        path += ` V ${startY + rowGap / 3} H ${lane} V ${endY - rowGap / 3} H ${endX}`;
        lane += 8;
      } else if (startX !== endX) {
        const mid = (startY + endY) / 2;
        const bend =
          Math.sign(endX - startX) * Math.min(14, Math.abs(endX - startX) / 2);
        path += ` Q ${startX} ${mid} ${startX + bend} ${mid} H ${endX - bend} Q ${endX} ${mid} ${endX} ${endY - 4}`;
      }
      path += ` V ${endY - 3} m -4 -5 l 4 5 l 4 -5`;
      links.push({
        path,
        sourceId: parent,
        targetId: id,
        key: `${parent}:${id}`,
      });
    }
  }

  return { nodes, links, width: lane, height };
}
