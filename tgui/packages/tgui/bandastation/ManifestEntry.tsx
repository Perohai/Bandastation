import type { ReactNode } from 'react';
import { Box, NoticeBox } from 'tgui-core/components';
import { FreightIcon, FreightRoute } from './FreightArt';
import {
  FreightDeadline,
  FreightReceipt,
  type FreightTerms,
} from './FreightBooking';

export type Contract = FreightTerms & {
  id: string;
  number?: string;
  waybill?: string | null;
  paperwork?: string | null;
  paperworkDone?: boolean;
  paperworkResult?: number;
  settling?: boolean;
  name: string;
  destination: string;
  source: string;
  kind: string;
  kindLabel: string;
  express: boolean;
  seized?: boolean;
  seconds: number;
  selected: boolean;
  ready: boolean;
  nearConsole?: boolean;
  terminalHandoffPending?: boolean;
  status: 'active' | 'failed' | 'completed' | 'neutralized';
  manual?: boolean;
  stage?: string;
  rating: number;
  reputationDelta: number;
  review?: string | null;
  fare: number | null;
  failure_reason?: string;
  lateDelivery?: boolean;
  lateEligible?: boolean;
  latePaid?: number;
  incident?: string;
  incidentSeconds: number;
};

const statusLabel = {
  active: 'В работе',
  completed: 'Доставлен',
  failed: 'Провален',
  neutralized: 'Закрыт',
};

export function ManifestEntry({
  contract,
  children,
}: {
  contract: Contract;
  children: ReactNode;
}) {
  return (
    <article className="FreightTicket">
      <div className="FreightRow">
        <FreightIcon kind={contract.kind} />
        <div className="FreightTicket__route">
          <div className="FreightTicket__name">
            {contract.name || 'Транспортный контракт'}
          </div>
          <Box color="label">
            {contract.kindLabel} · №{contract.number || '—'}
          </Box>
        </div>
        <div className="FreightTicket__terms">
          <div className="FreightKicker" data-status={contract.status}>
            {contract.express ? 'Срочно · ' : ''}
            {statusLabel[contract.status]}
          </div>
          {!contract.seized && contract.status === 'active' && (
            <FreightDeadline seconds={contract.seconds} />
          )}
        </div>
      </div>
      <FreightRoute
        source={contract.source}
        destination={contract.destination}
      />
      <div className="FreightTicket__body">
        {contract.incident && (
          <NoticeBox danger={contract.incidentSeconds > 0}>
            {contract.incidentSeconds > 0 && `${contract.incidentSeconds} с · `}
            {contract.incident}
          </NoticeBox>
        )}

        {contract.status === 'active' && !!contract.settling && (
          <NoticeBox>
            Сдача выполняется. Для пассажира может ожидаться подтверждение.
          </NoticeBox>
        )}
        {contract.status === 'active' &&
          !contract.settling &&
          !!contract.stage && (
            <Box className="FreightStage" bold mb={1}>
              {contract.stage}
            </Box>
          )}
        {contract.waybill && (
          <Box color="label">Накладная {contract.waybill}</Box>
        )}
        {contract.paperwork && (
          <Box color="label">
            Оформление: {contract.paperwork} ·{' '}
            {contract.paperworkDone
              ? contract.paperworkResult === 1
                ? 'выполнено (+5%)'
                : 'ошибка (−5%)'
              : 'необязательно, Alt+ЛКМ по грузу'}
          </Box>
        )}
        {contract.lateDelivery ? (
          <Box color="average">
            Остаток выплаты: {contract.reward} кр. (20% первоначального тарифа{' '}
            {contract.quoted} кр.)
          </Box>
        ) : contract.latePaid ? (
          <Box color="label">
            Поздняя сдача оплачена: {contract.latePaid} кр.
          </Box>
        ) : contract.seized ? (
          <Box>Выкуп партии · 40% тарифа · {contract.reward} кр.</Box>
        ) : (
          <FreightReceipt contract={contract} />
        )}

        {contract.kind === 'passenger' &&
          (contract.status === 'active' || contract.status === 'completed') && (
            <Box color="label">
              {contract.status === 'completed'
                ? contract.awaitingReview
                  ? 'Отзыв ещё не получен'
                  : `Оценка: ${contract.rating ? `${contract.rating}/5` : 'без оценки'}`
                : 'Оценка появится после успешной высадки. Она влияет на итоговую выплату и репутацию.'}
            </Box>
          )}
        {contract.status !== 'active' && (
          <Box
            color={
              contract.reputationDelta < 0
                ? 'bad'
                : contract.reputationDelta > 0
                  ? 'good'
                  : 'label'
            }
          >
            Репутация: {contract.reputationDelta > 0 ? '+' : ''}
            {contract.reputationDelta}
          </Box>
        )}
        {contract.review && <Box color="label">Отзыв: {contract.review}</Box>}
        {contract.status === 'neutralized' ? (
          <Box color="good">
            {contract.rewardPaid
              ? (contract.detentionBonus || 0) > 0
                ? `Опасный пассажир задержан. Тариф: ${contract.reward} кр. + премия за задержание: ${contract.detentionBonus} кр. (50% тарифа).`
                : `Поездка закрыта без оценки. ${contract.failure_reason || 'Поездка закрыта без согласия'}. Выплачено ${contract.reward} кр.`
              : `Перевозка прекращена. ${contract.failure_reason || 'Контракт закрыт'}. Без выплаты.`}
          </Box>
        ) : contract.status === 'failed' ? (
          <Box color="bad">
            {contract.lateDelivery
              ? contract.lateEligible
                ? 'Просрочен. Сдайте ящик у терминала первоначального получателя. Штраф репутации уже применён.'
                : 'Просрочен. Поздняя сдача сейчас недоступна.'
              : contract.latePaid
                ? 'Первоначальный контракт провален. Поздняя сдача не восстанавливает репутацию.'
                : `Провален: ${contract.failure_reason || 'Нарушены условия перевозки'}`}
          </Box>
        ) : contract.status === 'completed' ? (
          <Box color="good">
            {contract.awaitingReview
              ? 'Доставлен. Ожидается отзыв.'
              : 'Доставлен. Расчёт завершён.'}
          </Box>
        ) : (
          children
        )}
      </div>
    </article>
  );
}
