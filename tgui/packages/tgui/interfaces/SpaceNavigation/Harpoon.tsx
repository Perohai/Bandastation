import { useState } from 'react';
import { Button, Icon, Stack } from 'tgui-core/components';

import { useBackend } from '../../backend';
import { formatSeconds } from './BluespaceJump';
import { SegmentedProgress } from './SegmentedProgress';
import {
  distanceLabel,
  type HarpoonTelemetry,
  type NavigationData,
  speedLabel,
} from './types';

const modes = [
  ['in', 'Подтянуть', 'angles-left'],
  ['hold', 'Держать', 'pause'],
  ['out', 'Ослабить', 'angles-right'],
] as const;
const stabilizationLabels = {
  off: 'Стабилизация выкл.',
  slack: 'Ждём натяжения',
  sync: 'Синхронизация',
  stable: 'Скорость выровнена',
  power: 'Мало энергии',
  overload: 'Перегрузка',
};
const limitLabels = {
  power: 'Недостаточно энергии',
  force: null,
  winch: 'Тяга слишком велика для лебёдки',
  resistance: 'Цель преодолевает стабилизацию',
};
const watts = (value: number) => `${(value / 1000).toFixed(1)} кВт`;

type Command =
  | HarpoonTelemetry['mode']
  | 'stabilize'
  | 'disable_stabilization'
  | 'release'
  | 'board';

/** Only the firing ship's gunnery station can send orders to the emitter. */
export function Harpoon({
  field,
  scale,
  canControl = false,
  boarding,
}: {
  field: HarpoonTelemetry;
  scale: number;
  canControl?: boolean;
  boarding?: NavigationData['boarding'];
}) {
  const { act } = useBackend();
  const [details, setDetails] = useState(false);
  const command = (value: Command) =>
    act('harpoon', { id: field.id, command: value });
  const control = !field.incoming && canControl;
  const releaseEta = field.release_eta;
  const releasing = releaseEta !== null;
  const stabilizing = !!field.stabilization_enabled;
  const status = stabilizationLabels[field.stabilization_status];
  const warning = field.limit_reason && limitLabels[field.limit_reason];

  return (
    <>
      <div className="SpaceNavigation__screen-label">
        <strong className={field.incoming ? 'color-average' : undefined}>
          <Icon name="anchor" />{' '}
          {field.incoming ? 'ЧУЖОЙ ' : ''}«{field.model}»
          {field.contact !== null && ` · К${field.contact}`}
        </strong>
        <Button
          className="SpaceNavigation__field-info"
          icon="bolt"
          aria-label="Усилие и питание"
          aria-expanded={details}
          tooltip="Усилие и питание"
          selected={details}
          onClick={() => setDetails(!details)}
        >
          {watts(field.power_draw)}{' '}
          <Icon name={details ? 'caret-up' : 'caret-down'} />
        </Button>
      </div>
      <div className="SpaceNavigation__field">
        <div className="SpaceNavigation__field-meters">
          <div
            data-alert={
              field.load > 100
                ? 'danger'
                : field.load >= 75
                  ? 'warning'
                  : undefined
            }
          >
            <SegmentedProgress
              title="Нагрузка"
              value={field.load / 100}
              max={1.5}
              segments={15}
            />
          </div>
          <div data-alert={field.integrity < 30 ? 'danger' : undefined}>
            <SegmentedProgress
              title="Целостность"
              value={field.integrity / 100}
              segments={15}
            />
          </div>
        </div>
        <div className="SpaceNavigation__field-line">
          <span>
            Отн. скорость <b>{speedLabel(field.relative_speed, scale)}</b>
          </span>
          {control && (
            <span>
              Длина <b>{distanceLabel(field.length, scale)}</b>
            </span>
          )}
        </div>
        {control && stabilizing && !warning && field.load <= 100 && (
          <span>{status}</span>
        )}
        {field.load > 100 && (
          <strong className="color-bad">Перегрузка · поле разрушается</strong>
        )}
        {warning && <span className="color-average">{warning}</span>}
        {releasing && (
          <strong className="color-average">
            Сброс поля через {formatSeconds(releaseEta)}
          </strong>
        )}
        {control ? (
          <>
            <Stack wrap>
              {modes.map(([mode, label, icon]) => (
                <Stack.Item grow key={mode}>
                  <Button
                    fluid
                    icon={icon}
                    selected={field.mode === mode}
                    aria-pressed={field.mode === mode}
                    disabled={
                      releasing ||
                      (mode === 'in' && !!field.at_min) ||
                      (mode === 'out' && !!field.at_max)
                    }
                    onClick={() => command(mode)}
                  >
                    {label}
                  </Button>
                </Stack.Item>
              ))}
            </Stack>
            <Stack wrap>
              <Stack.Item grow>
                <Button
                  fluid
                  icon="arrows-to-circle"
                  aria-label="Стабилизация"
                  aria-pressed={stabilizing}
                  selected={stabilizing}
                  disabled={releasing}
                  tooltip={
                    stabilizing
                      ? 'Отключить стабилизацию'
                      : 'Гасить поперечную скорость при натяжении'
                  }
                  onClick={() =>
                    command(stabilizing ? 'disable_stabilization' : 'stabilize')
                  }
                >
                  Стабилизация
                </Button>
              </Stack.Item>
              <Stack.Item grow>
                <Button
                  fluid
                  icon="link"
                  disabled={!!field.boarding_problem || !!boarding || releasing}
                  onClick={() => command('board')}
                >
                  Абордаж
                </Button>
              </Stack.Item>
              <Stack.Item grow>
                <Button.Confirm
                  fluid
                  icon="link-slash"
                  color="bad"
                  confirmContent="Сбросить?"
                  disabled={releasing}
                  tooltip="Разомкнуть поле через 3 с. Подготовка абордажа продолжится."
                  onClick={() => command('release')}
                >
                  Сброс
                </Button.Confirm>
              </Stack.Item>
            </Stack>
            {!boarding && !releasing && (
              <span
                className={
                  field.boarding_problem ? 'color-average' : 'color-good'
                }
              >
                {field.boarding_problem
                  ? `Абордаж недоступен · ${field.boarding_problem}`
                  : 'Условия сближения соблюдены'}
              </span>
            )}
          </>
        ) : (
          <>
            <span>
              {
                { in: 'Подтягивание', hold: 'Удержание', out: 'Ослабление' }[
                  field.mode
                ]
              }{' '}
              {field.load <= 100 && !warning && ` · ${status}`}
            </span>
            {!!field.incoming && (
              <span className="color-average">
                <b>{field.anchor_area}</b> · Снимите якорь ломом или уничтожьте
                его.
              </span>
            )}
          </>
        )}
        {details && (
          <div className="SpaceNavigation__field-details">
            <span>Вдоль / поперёк</span>
            <b>
              {field.radial_load}% / {field.tangential_load}%
            </b>
            <span>Усилие поля (номинал {field.rated_force})</span>
            <b>{field.saturation}%</b>
            <span>Лебёдка (до {field.reel_speed} м/с)</span>
            <b>{watts(field.winch_power)}</b>
            <span>Стабилизатор</span>
            <b>{watts(field.stabilization_power)}</b>
            <span>Запрос стабилизатора</span>
            <b>{watts(field.requested_stabilization_power)}</b>
            <span>Доступно из запаса</span>
            <b>{watts(field.available_power)}</b>
          </div>
        )}
      </div>
    </>
  );
}
