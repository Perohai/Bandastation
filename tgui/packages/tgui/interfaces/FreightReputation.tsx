import { useBackend } from '../backend';
import { FreightContent } from '../bandastation/FreightArt';
import {
  FreightStandings,
  type FreightProgression,
  type Standing,
} from '../bandastation/FreightStandings';
import { Window } from '../layouts';

export const FreightReputation = () => {
  const { data } = useBackend<{
    reputation: Standing[];
    progress?: FreightProgression | null;
  }>();
  return (
    <Window width={500} height={600} title="Репутация корабля">
      <FreightContent title="Репутация">
        <FreightStandings
          reputation={data.reputation}
          progress={data.progress}
        />
      </FreightContent>
    </Window>
  );
};
