import { useBackend } from '../backend';
import { NtosWindow } from '../layouts';
import { SectorTradeReport } from './SectorTradeMonitor';
import type { TradeReport } from './SectorTradeMonitor/report';

type TraderReport = TradeReport & { denied?: boolean };

export function NtosSectorTradeMonitor() {
  const { data } = useBackend<TraderReport>();
  return (
    <NtosWindow width={640} height={620}>
      <NtosWindow.Content fitted className="SectorTradeMonitor">
        {data.denied ? (
          <main className="SectorTradeMonitor__body">
            <p>
              Торговая сводка доступна только экипажу торгового судна класса «Гермес».
            </p>
          </main>
        ) : (
          <SectorTradeReport
            defaultSort="demand"
            unavailableMessage="Нет связи с сектором корабля. Проверьте навигацию и повторите позже."
          />
        )}
      </NtosWindow.Content>
    </NtosWindow>
  );
}
