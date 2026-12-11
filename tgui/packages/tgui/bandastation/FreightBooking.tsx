import { Button } from 'tgui-core/components';

type Props = {
  offer: { reward: number; express: boolean; durationMinutes: number };
  disabled: boolean;
  accept: () => void;
};

export function FreightBooking({ offer, disabled, accept }: Props) {
  return (
    <Button
      fluid
      color={offer.express ? 'orange' : undefined}
      icon={offer.express ? 'bolt' : 'truck'}
      disabled={disabled}
      onClick={accept}
    >
      {offer.express ? `Срочно · ${offer.durationMinutes} мин` : `${offer.durationMinutes} мин`} · {offer.reward} кр.
    </Button>
  );
}
