import {
  Button,
  LabeledList,
  NoticeBox,
  ProgressBar,
  Section,
  Stack,
} from 'tgui-core/components';

import { useBackend } from '../../backend';
import { distanceLabel, type HarpoonTelemetry, speedLabel } from './types';

const buttonRole = { role: 'button' };

/** The target gets the same load warning and a local EVA destination, without emitter controls. */
export function Harpoon({
  field,
  scale,
  canControl = false,
}: {
  field: HarpoonTelemetry;
  scale: number;
  canControl?: boolean;
}) {
  const { act } = useBackend();
  const command = (value: string) => act('harpoon', { command: value });
  return (
    <Section
      title={field.incoming ? 'Вражеский силовой якорь' : 'Силовой якорь'}
    >
      <LabeledList>
        <LabeledList.Item label="Нагрузка">
          <ProgressBar
            value={field.load / 150}
            color={
              field.load > 100 ? 'bad' : field.load >= 75 ? 'average' : 'good'
            }
          >
            {field.load}%
          </ProgressBar>
        </LabeledList.Item>
        <LabeledList.Item label="Целостность">
          {field.integrity}%
        </LabeledList.Item>
        <LabeledList.Item label="Отн. скорость">
          {speedLabel(field.relative_speed, scale)}
        </LabeledList.Item>
        {canControl && (
          <LabeledList.Item label="Длина поля">
            {distanceLabel(field.length, scale)}
          </LabeledList.Item>
        )}
        <LabeledList.Item label="Режим">
          {
            { hold: 'Удержание', in: 'Подтягивание', out: 'Ослабление' }[
              field.mode
            ]
          }
        </LabeledList.Item>
      </LabeledList>
      {!!field.incoming && (
        <NoticeBox mt={1}>
          Якорь: {field.anchor_area}. Снимите ломом в EVA или уничтожьте.
        </NoticeBox>
      )}
      {field.release_eta !== null && (
        <NoticeBox mt={1}>
          Сброс поля через {Math.ceil(field.release_eta)} с
        </NoticeBox>
      )}
      {field.boarding_eta !== null && (
        <NoticeBox mt={1}>
          Абордаж через {Math.ceil(field.boarding_eta)} с
        </NoticeBox>
      )}
      {!field.incoming && canControl && (
        <>
          <Stack mt={1} wrap>
            {(
              [
                ['in', 'Подтянуть'],
                ['hold', 'Удерживать'],
                ['out', 'Ослабить'],
              ] as const
            ).map(([mode, label]) => (
              <Stack.Item key={mode}>
                <Button
                  {...buttonRole}
                  selected={field.mode === mode}
                  disabled={field.release_eta !== null}
                  onClick={() => command(mode)}
                >
                  {label}
                </Button>
              </Stack.Item>
            ))}
          </Stack>
          <Stack mt={1} wrap>
            <Stack.Item>
              <Button
                {...buttonRole}
                icon="link"
                disabled={
                  !!field.boarding_problem ||
                  field.boarding_eta !== null ||
                  field.release_eta !== null
                }
                tooltip={field.boarding_problem}
                onClick={() => command('board')}
              >
                Абордаж
              </Button>
            </Stack.Item>
            <Stack.Item>
              <Button
                {...buttonRole}
                icon="link-slash"
                color="bad"
                disabled={field.release_eta !== null}
                onClick={() => command('release')}
              >
                Сбросить
              </Button>
            </Stack.Item>
          </Stack>
        </>
      )}
    </Section>
  );
}
