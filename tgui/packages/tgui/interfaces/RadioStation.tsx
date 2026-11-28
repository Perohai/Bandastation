import { useState } from 'react';
import {
  Box,
  Button,
  Dropdown,
  Input,
  LabeledList,
  NoticeBox,
  Section,
  Stack,
} from 'tgui-core/components';

import { useBackend } from '../backend';
import { Window } from '../layouts';

type Profile = {
  id: string;
  name: string;
  voice: string;
  robotic: boolean;
};

type StudioData = {
  stationName: string;
  deskReady: boolean;
  transmitter: boolean;
  intersectorEnabled: boolean;
  longRangeReady: boolean;
  microphone: boolean;
  media: string | null;
  track: string | null;
  playing: boolean;
  cooldown: number;
  profiles: Profile[];
  maxProfiles: number;
  selected: string | null;
  voices: string[];
  phone: {
    number: string;
    caller: string | null;
    incoming: boolean;
    connected: boolean;
    live: boolean;
  } | null;
};

export function RadioStation() {
  const { act, data } = useBackend<StudioData>();
  const {
    cooldown,
    deskReady,
    intersectorEnabled,
    longRangeReady,
    maxProfiles,
    media,
    microphone,
    phone,
    playing,
    profiles,
    selected,
    stationName,
    track,
    transmitter,
    voices,
  } = data;
  const [stationDraft, setStationDraft] = useState<string | null>(null);
  const [profile, setProfile] = useState<Profile | null>(null);
  const onAir = transmitter && (microphone || playing || phone?.live);

  return (
    <Window title="Студия радиовещания" width={555} height={650}>
      <Window.Content scrollable>
        <Section
          title={stationName}
          buttons={
            <Box inline color={onAir ? 'bad' : 'label'} bold>
              {onAir ? 'ON AIR' : 'OFF AIR'}
            </Box>
          }
        >
          {!transmitter && (
            <NoticeBox danger>
              {deskReady
                ? 'Передатчик недоступен.'
                : 'Пульт обесточен, повреждён или открыт.'}
            </NoticeBox>
          )}
          <LabeledList>
            <LabeledList.Item label="Микрофон">
              <Button
                icon={microphone ? 'microphone' : 'microphone-slash'}
                selected={microphone}
                disabled={!transmitter && !microphone}
                onClick={() => act('mic')}
              >
                {microphone ? 'Открыт' : 'Закрыт'}
              </Button>
            </LabeledList.Item>
            <LabeledList.Item label="Охват">
              <Button
                icon="satellite-dish"
                selected={intersectorEnabled && longRangeReady}
                disabled={
                  !deskReady || (!longRangeReady && !intersectorEnabled)
                }
                tooltip="Для межсекторного эфира нужна рабочая антенна дальнего вещания"
                onClick={() => act('intersector')}
              >
                {intersectorEnabled && longRangeReady
                  ? 'Корабли всех секторов'
                  : 'Текущий сектор'}
              </Button>
              {intersectorEnabled && !longRangeReady && (
                <Box inline color="bad" ml={1}>
                  Дальняя антенна недоступна
                </Box>
              )}
            </LabeledList.Item>
            <LabeledList.Item label="Название">
              <Stack align="center">
                <Stack.Item grow>
                  <Input
                    fluid
                    maxLength={42}
                    value={stationDraft ?? stationName}
                    onChange={setStationDraft}
                  />
                </Stack.Item>
                <Stack.Item>
                  <Button
                    disabled={!deskReady || !stationDraft?.trim()}
                    onClick={() => {
                      act('rename', { name: stationDraft });
                      setStationDraft(null);
                    }}
                  >
                    Сохранить
                  </Button>
                </Stack.Item>
              </Stack>
            </LabeledList.Item>
          </LabeledList>
        </Section>

        <Section title="Проигрыватель">
          <LabeledList>
            <LabeledList.Item label="Носитель">
              {media
                ? track || 'Пустая запись'
                : 'Вставьте пластинку или кассету'}
            </LabeledList.Item>
            <LabeledList.Item label="Воспроизведение">
              <Button
                icon={playing ? 'stop' : 'play'}
                disabled={!playing && (!transmitter || !track || cooldown > 0)}
                onClick={() => act(playing ? 'stop' : 'play')}
              >
                {playing ? 'Остановить' : 'Запустить'}
              </Button>
              <Button
                icon="eject"
                disabled={!media}
                onClick={() => act('eject')}
              >
                Извлечь
              </Button>
              {!playing && cooldown > 0 && (
                <Box inline color="label" ml={1}>
                  Пауза {cooldown} с
                </Box>
              )}
            </LabeledList.Item>
          </LabeledList>
        </Section>

        <Section
          title="Голосовые профили"
          buttons={
            <Button
              icon="plus"
              disabled={!deskReady || profiles.length >= maxProfiles}
              onClick={() =>
                setProfile({
                  id: '',
                  name: '',
                  voice: voices[0],
                  robotic: false,
                })
              }
            >
              Новый
            </Button>
          }
        >
          <Stack vertical>
            <Stack.Item>
              <Button
                selected={!selected}
                disabled={!deskReady}
                onClick={() => act('select_profile', { id: null })}
              >
                Свой голос
              </Button>
            </Stack.Item>
            {profiles.map((entry) => (
              <Stack.Item key={entry.id}>
                <Stack>
                  <Stack.Item grow>
                    <Button
                      fluid
                      selected={selected === entry.id}
                      disabled={!deskReady}
                      onClick={() => act('select_profile', { id: entry.id })}
                    >
                      {entry.name} · {entry.voice}
                    </Button>
                  </Stack.Item>
                  <Stack.Item>
                    <Button
                      icon="pen"
                      tooltip="Редактировать профиль"
                      disabled={!deskReady}
                      onClick={() => setProfile(entry)}
                    />
                    <Button
                      icon="trash"
                      tooltip="Удалить профиль"
                      disabled={!deskReady}
                      onClick={() => {
                        act('delete_profile', { id: entry.id });
                        if (profile?.id === entry.id) {
                          setProfile(null);
                        }
                      }}
                    />
                  </Stack.Item>
                </Stack>
              </Stack.Item>
            ))}
            {profile && (
              <Stack.Item>
                <Stack>
                  <Stack.Item grow>
                    <Input
                      fluid
                      placeholder="Имя в эфире"
                      value={profile.name}
                      maxLength={42}
                      onChange={(name) => setProfile({ ...profile, name })}
                    />
                  </Stack.Item>
                  <Stack.Item>
                    <Dropdown
                      options={voices}
                      selected={profile.voice}
                      onSelected={(voice) => setProfile({ ...profile, voice })}
                    />
                  </Stack.Item>
                  <Stack.Item>
                    <Button
                      icon="robot"
                      selected={profile.robotic}
                      tooltip="Роботизированный голос"
                      onClick={() =>
                        setProfile({ ...profile, robotic: !profile.robotic })
                      }
                    />
                    <Button
                      icon="check"
                      disabled={!deskReady || !profile.name.trim()}
                      onClick={() => {
                        act('save_profile', {
                          ...profile,
                          id: profile.id || null,
                          robotic: Number(profile.robotic),
                        });
                        setProfile(null);
                      }}
                    >
                      Сохранить профиль
                    </Button>
                    <Button
                      icon="times"
                      tooltip="Закрыть редактор"
                      onClick={() => setProfile(null)}
                    />
                  </Stack.Item>
                </Stack>
              </Stack.Item>
            )}
          </Stack>
        </Section>

        {phone && (
          <Section title={`Телефонная линия · ${phone.number}`}>
            <LabeledList>
              <LabeledList.Item label="Состояние">
                {phone.incoming
                  ? `Входящий · ${phone.caller}`
                  : phone.connected
                    ? `${phone.caller} · ${phone.live ? 'в эфире' : 'вне эфира'}`
                    : 'Ожидание звонка'}
              </LabeledList.Item>
            </LabeledList>
            {phone.incoming && (
              <>
                <Button
                  icon="phone"
                  disabled={!deskReady}
                  onClick={() => act('answer')}
                >
                  Принять
                </Button>
                <Button
                  icon="phone-slash"
                  disabled={!deskReady}
                  onClick={() => act('reject')}
                >
                  Отклонить
                </Button>
              </>
            )}
            {phone.connected && (
              <Button
                icon="broadcast-tower"
                selected={phone.live}
                disabled={!transmitter && !phone.live}
                onClick={() => act('patch')}
              >
                {phone.live ? 'Убрать из эфира' : 'Вывести в эфир'}
              </Button>
            )}
          </Section>
        )}
      </Window.Content>
    </Window>
  );
}
