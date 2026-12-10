import {
  ByondUi,
  Button,
  LabeledList,
  NoticeBox,
  Section,
  Stack,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { NtosWindow } from '../layouts';

type Data = {
  mapRef: string;
  missing: boolean;
  reason?: string;
  ship?: string;
  camera?: string;
  decks?: number[];
  selectedDeck?: number;
  selectedTile?: string | null;
};

export const NtosFreightCameraPrototype = () => {
  const { act, data } = useBackend<Data>();

  return (
    <NtosWindow width={920} height={700}>
      <NtosWindow.Content>
        {data.missing ? (
          <NoticeBox danger>
            {data.reason || 'Грузовая камера недоступна.'}
          </NoticeBox>
        ) : (
          <Stack fill vertical>
            <Stack.Item>
              <Section title="Подключение">
                <LabeledList>
                  <LabeledList.Item label="Корабль">
                    {data.ship || '—'}
                  </LabeledList.Item>
                  <LabeledList.Item label="Камера">
                    {data.camera || '—'}
                  </LabeledList.Item>
                </LabeledList>
              </Section>
            </Stack.Item>
            <Stack.Item>
              <Section title="Палуба">
                <Stack align="center">
                  {(data.decks || []).map((z) => (
                    <Stack.Item key={z}>
                      <Button
                        selected={data.selectedDeck === z}
                        onClick={() => act('select_deck', { z })}
                      >
                        Z-{z}
                      </Button>
                    </Stack.Item>
                  ))}
                  <Stack.Item grow />
                  <Stack.Item>
                    <Button
                      icon="times"
                      disabled={!data.selectedTile}
                      onClick={() => act('clear_selection')}
                    >
                      Сбросить выбор
                    </Button>
                  </Stack.Item>
                </Stack>
              </Section>
            </Stack.Item>
            <Stack.Item grow>
              <Section fill title="Изображение грузовой камеры">
                <ByondUi
                  height="100%"
                  width="100%"
                  params={{
                    id: data.mapRef,
                    type: 'map',
                  }}
                />
              </Section>
            </Stack.Item>
            <Stack.Item>
              <NoticeBox info>
                {data.selectedTile
                  ? 'Выбранный тайл: ' + data.selectedTile
                  : 'Нажмите на тайл изображения. Прототип проверяет передачу координат; размещение груза пока отключено.'}
              </NoticeBox>
            </Stack.Item>
          </Stack>
        )}
      </NtosWindow.Content>
    </NtosWindow>
  );
};
