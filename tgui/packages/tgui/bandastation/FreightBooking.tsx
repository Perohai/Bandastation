import type { ReactNode } from 'react';
import { Box, Button, Icon } from 'tgui-core/components';
import { FreightIcon, FreightRoute } from './FreightArt';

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
      Документы не проверены. Рекомендуется охрана.
    </Box>
  );
}

function ServicePrice({ serviceLabel, serviceDelta = 0 }: ServiceTerms) {
  if (!serviceLabel) {
    return null;
  }
  return (
    <Box bold color={serviceDelta > 0 ? 'good' : 'label'}>
      {serviceLabel} · {serviceDelta > 0 ? '+' : ''}
      {serviceDelta} кр. в тарифе
    </Box>
  );
}

export function FreightTicket({
  offer,
  disabled,
  accept,
  children,
  chooseTile,
  source,
}: Props & { children: ReactNode; source: string; chooseTile?: () => void }) {
  return (
    <article className="FreightTicket">
      <div className="FreightRow">
        <FreightIcon kind={offer.kind} />
        <div className="FreightTicket__route">
          <div className="FreightTicket__name">
            {offer.shipment || offer.kindLabel}
          </div>
          <span className="FreightMeta">{offer.kindLabel}</span>
        </div>
        <div className="FreightTicket__terms">
          <div className="FreightPrice">
            {offer.reward.toLocaleString('ru-RU')} кр.
          </div>
          <span className={offer.express ? 'FreightRush' : 'FreightMeta'}>
            <Icon name={offer.express ? 'bolt' : 'clock'} />{' '}
            {offer.express ? 'Срочно · ' : ''}
            {offer.durationMinutes} мин
          </span>
        </div>
      </div>
      <FreightRoute source={source} destination={offer.destination} />
      <div className="FreightTicket__body">
        {!!offer.awardsCharter && (
          <Box color="orange">
            За доставку · до конца смены этот отправитель пополняет доску за 1
            мин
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
        {children}
      </div>
      <div className="FreightRow FreightTicket__foot">
        <div>
          <details className="FreightHelp">
            <summary>
              {offer.distance > 0
                ? `Условия · ${offer.distance} ед.`
                : 'Условия доставки'}
            </summary>
            <ServicePrice {...offer} />
            {offer.kind === 'heavy'
              ? 'Погрузка и сдача через камеру · три клетки в ряд'
              : offer.kind === 'passenger'
                ? 'Встреча у терминала · посадка и высадка с сопровождением'
                : 'Забрать у терминала · выгрузить у терминала назначения'}
            {offer.distance > 0 && (
              <div>
                Минимум {Math.ceil(offer.distance / offer.durationMinutes)}{' '}
                ед./мин по прямой без запаса на стыковку.
                {offer.distanceBonus > 0 &&
                  ` Включено +${offer.distanceBonus} кр. за дальность.`}
              </div>
            )}
          </details>
        </div>
        {chooseTile ? (
          <Button icon="video" onClick={chooseTile}>
            Выбрать место в трюме
          </Button>
        ) : (
          <FreightBooking offer={offer} disabled={disabled} accept={accept} />
        )}
      </div>
    </article>
  );
}

function FreightBooking({ offer, disabled, accept }: Props) {
  const content =
    offer.kind === 'passenger' ? 'Взять пассажира' : 'Принять заказ';
  if (requiresEscort(offer)) {
    return (
      <Button.Confirm
        className="FreightPrimary"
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
      className="FreightPrimary"
      color={offer.express ? 'orange' : undefined}
      icon="arrow-right"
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
  const {
    base,
    quoted,
    expressBonus,
    routeBonus,
    reward,
    rewardPaid,
    detentionBonus,
  } = contract;
  const distance = quoted - base - expressBonus - (contract.serviceDelta || 0);
  const active = contract.status === 'active';
  const { paperworkDelta = 0, invoiceDelta = 0 } = contract;
  const adjustment =
    reward -
    quoted -
    (rewardPaid ? routeBonus : 0) -
    paperworkDelta -
    invoiceDelta;
  const total = rewardPaid ? reward + (detentionBonus || 0) : 0;
  return (
    <Box>
      <ServicePrice {...contract} />
      {!!contract.witness && (
        <Box>
          Акт осмотра · {contract.witness} · возмещение 50% удержания за
          происшествие
        </Box>
      )}
      {active && requiresEscort(contract) && <EscortNotice />}
      <details className="FreightHelp">
        <summary>Расчёт тарифа</summary>
        Ставка {base}
        {expressBonus > 0 && ` · срочность +${expressBonus}`}
        {distance > 0 && ` · дальность +${distance}`}
        {routeBonus > 0 && ` · попутная сдача +${routeBonus}`}
        {!!paperworkDelta &&
          ` · оформление ${paperworkDelta > 0 ? '+' : ''}${paperworkDelta}`}
        {!!invoiceDelta && ` · накладная ${invoiceDelta}`}
        {!!detentionBonus && ` · задержание +${detentionBonus}`}
        {(active || !!rewardPaid) &&
          !!adjustment &&
          ` · ${contract.kind === 'passenger' ? 'оценка' : 'условия перевозки'} ${adjustment > 0 ? '+' : ''}${adjustment}`}
        {' кр.'}
      </details>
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
      <Icon name="clock" /> Осталось {Math.floor(seconds / 60)} мин{' '}
      {seconds % 60} с
    </Box>
  );
}
