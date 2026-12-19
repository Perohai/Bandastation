import { useLayoutEffect, useMemo, useRef, useState } from 'react';
import { Box, Button, Icon } from 'tgui-core/components';
import { addScrollableNode, removeScrollableNode } from 'tgui-core/events';
import {
  layoutTree,
  nodeHeight,
  nodeWidth,
  type Upgrade,
  type UpgradeDefinition,
} from './layoutTree';

export function isComplete(node: Upgrade) {
  return node.maxLevel !== null && node.level >= node.maxLevel;
}

type Props = {
  category: string;
  definitions: UpgradeDefinition[];
  upgradesById: Map<string, Upgrade>;
  selectedId?: string;
  onSelect: (upgrade: Upgrade) => void;
};

export function HiveTree({
  category,
  definitions,
  upgradesById,
  selectedId,
  onSelect,
}: Props) {
  const viewportRef = useRef<HTMLDivElement>(null);
  const [size, setSize] = useState({ width: 0, height: 0 });
  const [zoom, setZoom] = useState<number | 'fit' | null>(null);
  const zoomAnchor = useRef<{ x: number; y: number } | null>(null);
  const lastTarget = useRef<string | undefined>(undefined);
  const { nodes, links, width, height } = useMemo(
    () => layoutTree(definitions, category, size.width, size.height),
    [definitions, category, size.width, size.height],
  );
  const fit =
    width && height && size.width && size.height
      ? Math.min(1, size.width / width, size.height / height)
      : 1;
  // Leave small windows scrollable until the player explicitly requests a fit.
  const scale = zoom === 'fit' ? fit : (zoom ?? Math.max(0.75, fit));
  const minZoom = Math.min(fit, 0.35);
  const maxZoom = 1.5;

  useLayoutEffect(() => {
    const viewport = viewportRef.current!;
    addScrollableNode(viewport);
    const measure = () => {
      const { clientWidth: width, clientHeight: height } = viewport;
      setSize((old) =>
        old.width === width && old.height === height ? old : { width, height },
      );
    };
    measure();
    const observer = new ResizeObserver(measure);
    observer.observe(viewport);
    return () => {
      observer.disconnect();
      removeScrollableNode(viewport);
    };
  }, []);

  useLayoutEffect(() => {
    const viewport = viewportRef.current!;
    const anchor = zoomAnchor.current;
    if (anchor) {
      viewport.scrollTo({
        left: anchor.x * viewport.scrollWidth - viewport.clientWidth / 2,
        top: anchor.y * viewport.scrollHeight - viewport.clientHeight / 2,
      });
      zoomAnchor.current = null;
    }

    if (
      selectedId &&
      width &&
      size.width &&
      lastTarget.current !== selectedId
    ) {
      const target = nodes.find(
        (node) => node.upgrade.id === selectedId && !node.external,
      );
      if (target) {
        const x = target.x * scale - viewport.scrollLeft;
        const y = target.y * scale - viewport.scrollTop;
        if (
          x < 0 ||
          x + nodeWidth * scale > size.width ||
          y < 0 ||
          y + nodeHeight * scale > size.height
        ) {
          viewport.scrollTo({
            left: (target.x + nodeWidth / 2) * scale - size.width / 2,
            top: (target.y + nodeHeight / 2) * scale - size.height / 2,
          });
        }
        lastTarget.current = selectedId;
      }
    }
  });

  function changeZoom(next: number) {
    const viewport = viewportRef.current!;
    const nextScale = Math.max(minZoom, Math.min(maxZoom, next));
    if (nextScale === scale) {
      return;
    }
    zoomAnchor.current = {
      x:
        (viewport.scrollLeft + viewport.clientWidth / 2) / viewport.scrollWidth,
      y:
        (viewport.scrollTop + viewport.clientHeight / 2) /
        viewport.scrollHeight,
    };
    setZoom(nextScale);
  }

  const connections = links.map((link) => ({
    ...link,
    owned: !!upgradesById.get(link.sourceId)?.level,
    active: link.sourceId === selectedId || link.targetId === selectedId,
  }));

  return (
    <div className="Hive-canvas">
      <div
        aria-label="Дерево улучшений"
        className="Hive-viewport"
        ref={viewportRef}
      >
        {!nodes.length && <Box m={2}>В этой категории пока нет улучшений.</Box>}
        <div
          className="Hive-graphBounds"
          style={{ width: width * scale, height: height * scale }}
        >
          <div
            className="Hive-graph"
            style={{ width, height, transform: `scale(${scale})` }}
          >
            <svg
              width={width}
              height={height}
              className="Hive-links"
              aria-hidden="true"
            >
              {connections
                .sort(
                  (a, b) =>
                    Number(a.active) - Number(b.active) ||
                    Number(a.owned) - Number(b.owned),
                )
                .map(({ path, key, owned, active }) => (
                  <path
                    key={key}
                    d={path}
                    data-owned={owned}
                    data-active={active}
                  />
                ))}
            </svg>
            {nodes.map(({ upgrade: definition, external, x, y }) => {
              const upgrade = upgradesById.get(definition.id);
              if (!upgrade) {
                return null;
              }
              const complete = isComplete(upgrade);
              return (
                <button
                  type="button"
                  aria-label={
                    external
                      ? `${upgrade.name}, открыть раздел «${upgrade.category}»`
                      : undefined
                  }
                  aria-pressed={
                    external ? undefined : selectedId === upgrade.id
                  }
                  className="Hive-node"
                  data-terminal={
                    !!upgrade.requires.length &&
                    !external &&
                    !links.some((link) => link.sourceId === upgrade.id)
                  }
                  data-external={external}
                  style={{
                    left: x,
                    top: y,
                    width: nodeWidth,
                    height: nodeHeight,
                  }}
                  key={upgrade.id}
                  onClick={() => onSelect(upgrade)}
                >
                  <span className="Hive-nodeIcon" aria-hidden="true">
                    <Icon name={upgrade.icon} />
                  </span>
                  <span className="Hive-nodeText">
                    <strong>{upgrade.name}</strong>
                    {external ? (
                      <span>
                        <Icon name="arrow-up-right-from-square" />{' '}
                        {upgrade.category}
                      </span>
                    ) : complete ? (
                      <span className="Hive-owned">
                        <Icon name="check" /> Изучено
                      </span>
                    ) : (
                      <span
                        className={
                          upgrade.available
                            ? 'Hive-price--available'
                            : undefined
                        }
                      >
                        <Icon
                          name={upgrade.available ? 'leaf' : 'lock'}
                          aria-label={
                            upgrade.available ? 'Доступно' : 'Закрыто'
                          }
                        />{' '}
                        {upgrade.cost} биомассы
                      </span>
                    )}
                    {!external && upgrade.maxLevel !== 1 && (
                      <span className="Hive-level">
                        {upgrade.maxLevel === null ? (
                          <>
                            <Icon name="rotate-right" /> Куплено {upgrade.level}
                          </>
                        ) : (
                          <>
                            Уровень {upgrade.level} / {upgrade.maxLevel}
                          </>
                        )}
                      </span>
                    )}
                  </span>
                </button>
              );
            })}
          </div>
        </div>
      </div>
      {!!nodes.length && (
        <div className="Hive-toolbar">
          <div className="Hive-legend">
            <span>
              <Icon name="check" /> Изучено
            </span>
            <span>
              <Icon name="leaf" /> Доступно
            </span>
            <span>
              <Icon name="lock" /> Закрыто
            </span>
          </div>
          <div className="Hive-zoom">
            <Button
              icon="minus"
              aria-label="Уменьшить масштаб"
              tooltip="Уменьшить масштаб"
              disabled={scale <= minZoom}
              onClick={() => changeZoom(scale / 1.2)}
            />
            <span>{Math.round(scale * 100)}%</span>
            <Button
              icon="plus"
              aria-label="Увеличить масштаб"
              tooltip="Увеличить масштаб"
              disabled={scale >= maxZoom}
              onClick={() => changeZoom(scale * 1.2)}
            />
            <Button
              icon="expand"
              aria-label="Вместить дерево"
              tooltip="Вместить дерево"
              onClick={() => {
                setZoom('fit');
                viewportRef.current?.scrollTo(0, 0);
              }}
            />
          </div>
        </div>
      )}
    </div>
  );
}
