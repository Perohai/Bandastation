/// Canonical path staged by the mapper.
#define RADIO_STATION_MAP "_maps/map_files/overmap_sites/radio_station.dmm"
/// Maximum number of saved stage personae on a studio desk.
#define RADIO_STATION_MAX_PROFILES 6
/// Maximum distance from the studio microphone.
#define RADIO_STATION_MIC_RANGE 3
/// Shared debounce between outgoing speech packets from one studio.
#define RADIO_STATION_SPEECH_COOLDOWN (0.7 SECONDS)
/// Delay before another track may start after the current one ends.
#define RADIO_STATION_MUSIC_COOLDOWN (15 SECONDS)
/// Refresh interval for currently streaming music.
#define RADIO_STATION_MUSIC_REFRESH (1 SECONDS)
/// Playback gain at the maximum setting of the listener's music preference.
#define RADIO_STATION_MUSIC_VOLUME 50
