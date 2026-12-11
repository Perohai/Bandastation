import { Button } from 'tgui-core/components';

type Props = {
  offer: { reward: number; express: boolean };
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
      {offer.express ? 'Срочно · 10 мин' : '20 мин'} · {offer.reward} кр.
    </Button>
  );
}
