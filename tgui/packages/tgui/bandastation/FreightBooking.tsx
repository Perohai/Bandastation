import { Button, Stack } from 'tgui-core/components';

type Props = {
  offer: { reward: number; expressReward: number };
  disabled: boolean;
  accept: (express: boolean) => void;
};

export function FreightBooking({ offer, disabled, accept }: Props) {
  return (
    <Stack vertical>
      <Stack.Item>
        <Button fluid icon="truck" disabled={disabled} onClick={() => accept(false)}>
          30 мин · {offer.reward} кр.
        </Button>
      </Stack.Item>
      <Stack.Item>
        <Button
          fluid
          color="orange"
          icon="bolt"
          disabled={disabled}
          onClick={() => accept(true)}
        >
          Срочно · 15 мин · {offer.expressReward} кр.
        </Button>
      </Stack.Item>
    </Stack>
  );
}
