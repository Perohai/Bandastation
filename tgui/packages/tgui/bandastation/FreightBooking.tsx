import { Box, Button } from 'tgui-core/components';

export type Offer = {
  id: string;
  destination: string;
  kind: string;
  kindLabel: string;
  reward: number;
  express: boolean;
  durationMinutes: number;
  shipment: string;
  ready: boolean;
  distance: number;
  distanceBonus: number;
  routeBonus: number;
  paperwork?: string | null;
};

export type FreightTerms = {
  base: number;
  quoted: number;
  expressBonus: number;
  routeBonus: number;
  reward: number;
  rewardPaid?: boolean;
  detentionBonus?: number;
};

type Props = {
  offer: Offer;
  disabled: boolean;
  accept: () => void;
};

function requiresEscort({ kind, express }: { kind: string; express: boolean }) {
  return kind === 'passenger' && express;
}

function EscortNotice() {
  return (
    <Box bold color="orange">
      Повышенный риск · документы не проверены. Рекомендована охрана.
    </Box>
  );
}

export function FreightDetails({ offer }: { offer: Offer }) {
  return (
    <>
      <Box>{offer.kindLabel} · {offer.shipment}</Box>
      {offer.distance > 0 && (
        <Box color="label">
          Путь {offer.distance} ед.
          {offer.distanceBonus > 0 && ` · Включено +${offer.distanceBonus} кр.`}
        </Box>
      )}
      {offer.routeBonus > 0 && (
        <Box color="good">
          По пути · +{offer.routeBonus} кр. со второй сдачи в узел
        </Box>
      )}
      {!!offer.paperwork && (
        <Box>По желанию · {offer.paperwork} (+5%, ошибка −5%)</Box>
      )}
      {requiresEscort(offer) && <EscortNotice />}
    </>
  );
}

export function FreightBooking({ offer, disabled, accept }: Props) {
  const content = (
    <>
      {offer.express ? 'Срочно' : 'Принять'} · {offer.durationMinutes} мин · {offer.reward} кр.
    </>
  );
  if (requiresEscort(offer)) {
    return (
      <Button.Confirm
        fluid
        color="orange"
        icon="user-shield"
        confirmContent="Принять риск?"
        disabled={disabled}
        onClick={accept}
      >
        {content}
      </Button.Confirm>
    );
  }
  return (
    <Button
      fluid
      color={offer.express ? 'orange' : undefined}
      icon={offer.express ? 'bolt' : 'truck'}
      disabled={disabled}
      onClick={accept}
    >
      {content}
    </Button>
  );
}

export function FreightReceipt({
  contract,
}: {
  contract: FreightTerms & { status: string; kind: string; express: boolean };
}) {
  const { base, quoted, expressBonus, routeBonus, reward, rewardPaid, detentionBonus } = contract;
  const distance = quoted - base - expressBonus;
  const active = contract.status === 'active';
  const adjustment = reward - quoted - (rewardPaid ? routeBonus : 0);
  const total = rewardPaid ? reward + (detentionBonus || 0) : 0;
  return (
    <Box>
      {active && requiresEscort(contract) && <EscortNotice />}
      <Box color="label">
        Ставка {base}
        {expressBonus > 0 && ` · срочность +${expressBonus}`}
        {distance > 0 && ` · дальность +${distance}`}
        {routeBonus > 0 && ` · попутная сдача +${routeBonus}`}
        {!!detentionBonus && ` · задержание +${detentionBonus}`}
        {(active || !!rewardPaid) && !!adjustment &&
          ` · корректировка ${adjustment > 0 ? '+' : ''}${adjustment}`}
        {' кр.'}
      </Box>
      <Box bold>
        {active
          ? `Предварительно · ${reward + routeBonus} кр.`
          : `Начислено кораблю · ${total} кр.`}
      </Box>
    </Box>
  );
}
