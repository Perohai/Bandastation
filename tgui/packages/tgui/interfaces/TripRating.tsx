import { type KeyboardEvent, useState } from 'react';
import { Autofocus, Icon } from 'tgui-core/components';
import { isEscape } from 'tgui-core/keys';
import { useBackend } from '../backend';
import { Window } from '../layouts';
import '../styles/interfaces/TripRating.scss';

type TripRatingData = {
  title: string;
  message: string;
  carrier: string | null;
  origin: string;
  destination: string;
  items: string[];
  timeout: number;
};

export function TripRating() {
  const { act, data } = useBackend<TripRatingData>();
  const { carrier, origin, destination, items = [], timeout } = data;
  const [rating, setRating] = useState(0);
  const [hover, setHover] = useState(0);
  const shown = hover || rating;

  function submit() {
    if (rating) {
      act('submit', { entry: items[rating - 1] });
    }
  }

  function onKeyDown(event: KeyboardEvent<HTMLDivElement>) {
    const { key } = event;
    if (isEscape(key)) {
      act('cancel');
    } else if (
      key === 'Enter' &&
      !(event.target instanceof HTMLButtonElement)
    ) {
      submit();
    } else if (key === 'ArrowRight' || key === 'ArrowLeft') {
      setRating(
        Math.max(
          1,
          Math.min(items.length, rating + (key === 'ArrowRight' ? 1 : -1)),
        ),
      );
    } else if (/^[1-5]$/.test(key)) {
      setRating(Number(key));
    } else {
      return;
    }
    event.preventDefault();
    setHover(0);
  }

  return (
    <Window title={data.title} width={410} height={396}>
      <Window.Content className="TripRating" onKeyDown={onKeyDown}>
        <Autofocus />
        <div
          className="TripRating__timer"
          style={{ width: `${timeout * 100}%` }}
        />
        <div className="TripRating__ticket">
          <div className="TripRating__status">
            <Icon name="circle-check" /> Поездка завершена
          </div>
          <div className="TripRating__ship" title={carrier || undefined}>
            {carrier || 'Пассажирский рейс'}
          </div>
          <div className="TripRating__route">
            <span title={origin}>{origin}</span>
            <Icon name="arrow-right-long" />
            <span title={destination}>{destination}</span>
          </div>
        </div>
        <h2>{data.message}</h2>
        <div className="TripRating__stars" onMouseLeave={() => setHover(0)}>
          {items.map((label, index) => (
            <button
              type="button"
              key={label}
              aria-label={`${index + 1} из ${items.length}. ${label}`}
              aria-pressed={rating === index + 1}
              className={index < shown ? 'is-lit' : undefined}
              onMouseEnter={() => setHover(index + 1)}
              onClick={() => setRating(index + 1)}
            >
              <Icon name="star" />
            </button>
          ))}
        </div>
        <div className="TripRating__label" aria-live="polite">
          {items[shown - 1] || 'Выберите оценку'}
        </div>
        <div className="TripRating__hint">Оценка влияет на оплату экипажа</div>
        <div className="TripRating__actions">
          <button type="button" onClick={() => act('cancel')}>
            Без оценки
          </button>
          <button type="button" disabled={!rating} onClick={submit}>
            Отправить оценку
          </button>
        </div>
      </Window.Content>
    </Window>
  );
}
