import { useState } from 'react';
import { Box, Button } from 'tgui-core/components';

type ServiceTerms = {
  serviceLabel?: string;
  serviceDelta?: number;
};

export type Offer = ServiceTerms & {
  awardsCharter?: boolean;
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
  placementIssue?: string | null;
  distanceBonus: number;
  routeBonus: number;
  paperwork?: string | null;
};

export type FreightTerms = ServiceTerms & {
  paperworkDelta?: number;
  invoiceDelta?: number;
  awaitingReview?: boolean;
  witness?: string | null;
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
  return kind === 'passenger' && !!express;
}

function EscortNotice() {
  return (
    <Box bold color="orange">
      Повышенный риск · документы не проверены. Рекомендована охрана.
    </Box>
  );
}

function ServicePrice({ serviceLabel, serviceDelta = 0 }: ServiceTerms) {
  if (!serviceLabel) {
    return null;
  }
  return (
    <Box bold color={serviceDelta > 0 ? 'good' : 'label'}>
      {serviceLabel} · {serviceDelta > 0 ? '+' : ''}{serviceDelta} кр. в тарифе
    </Box>
  );
}

export function FreightDetails({ offer }: { offer: Offer }) {
  const [showDistance, setShowDistance] = useState(false);
  return (
    <>
      <ServicePrice {...offer} />
      {!!offer.awardsCharter && (
        <Box color="orange">
          За доставку · до конца смены этот отправитель пополняет доску за 1 мин
        </Box>
      )}
      <Box>{offer.kindLabel} · {offer.shipment}</Box>
      <Box color="label">
        {offer.kind === 'heavy'
          ? 'Погрузка и сдача через камеру · три клетки в ряд'
          : offer.kind === 'passenger'
            ? 'Встреча у терминала · посадка и высадка с сопровождением'
            : 'Забрать у терминала · выгрузить у терминала назначения'}
      </Box>
      {offer.distance > 0 && (
        <>
          <Button onClick={() => setShowDistance((prev) => !prev)}>Справка</Button>
          {showDistance && (
            <Box color="label">
              Путь {offer.distance} ед. · минимум {Math.ceil(offer.distance / offer.durationMinutes)} ед./мин по прямой
              {' · без запаса на стыковку'}
              {offer.distanceBonus > 0 && ` · Включено +${offer.distanceBonus} кр.`}
            </Box>
          )}
        </>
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
  const distance = quoted - base - expressBonus - (contract.serviceDelta || 0);
  const active = contract.status === 'active';
  const { paperworkDelta = 0, invoiceDelta = 0 } = contract;
  const adjustment = reward - quoted - (rewardPaid ? routeBonus : 0) - paperworkDelta - invoiceDelta;
  const total = rewardPaid ? reward + (detentionBonus || 0) : 0;
  return (
    <Box>
      <ServicePrice {...contract} />
      {!!contract.witness && (
        <Box>Акт осмотра · {contract.witness} · возмещение 50% удержания за происшествие</Box>
      )}
      {active && requiresEscort(contract) && <EscortNotice />}
      <Box color="label">
        Ставка {base}
        {expressBonus > 0 && ` · срочность +${expressBonus}`}
        {distance > 0 && ` · дальность +${distance}`}
        {routeBonus > 0 && ` · попутная сдача +${routeBonus}`}
        {!!paperworkDelta && ` · оформление ${paperworkDelta > 0 ? '+' : ''}${paperworkDelta}`}
        {!!invoiceDelta && ` · накладная ${invoiceDelta}`}
        {!!detentionBonus && ` · задержание +${detentionBonus}`}
        {(active || !!rewardPaid) && !!adjustment &&
          ` · ${contract.kind === 'passenger' ? 'оценка' : 'условия перевозки'} ${adjustment > 0 ? '+' : ''}${adjustment}`}
        {' кр.'}
      </Box>
      <Box bold>
        {active
          ? `Предварительно · ${reward + routeBonus} кр.`
          : contract.awaitingReview
            ? `Начислено ${total} кр. · ожидается отзыв, сумма может измениться`
            : `Начислено кораблю · ${total} кр.`}
      </Box>
    </Box>
  );
}

export function FreightDeadline({ seconds }: { seconds: number }) {
  const color = seconds <= 60 ? 'bad' : seconds <= 5 * 60 ? 'orange' : 'good';
  return (
    <Box bold color={color}>
      Осталось {Math.floor(seconds / 60)} мин {seconds % 60} с
    </Box>
  );
}
