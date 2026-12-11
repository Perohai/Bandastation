import { Button } from 'tgui-core/components';

type Props = {
  offer: { reward: number; express: boolean; durationMinutes: number };
  disabled: boolean;
  accept: () => void;
};

export function FreightBooking({ offer, disabled, accept }: Props) {
  const deadline = `${offer.express ? 'Срочно · ' : ''}${offer.durationMinutes} мин`;

  return (
    <Button
      fluid
      color={offer.express ? 'orange' : undefined}
      icon={offer.express ? 'bolt' : 'truck'}
      disabled={disabled}
      onClick={accept}
    >
      {deadline} · {offer.reward} кр.
    </Button>
  );
}
