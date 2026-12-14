import { useBackend } from '../backend';
import {
  FreightStandings,
  type Standing,
} from '../bandastation/FreightStandings';
import { Window } from '../layouts';

export const FreightReputation = () => {
  const { data } = useBackend<{ reputation: Standing[] }>();
  return (
    <Window width={500} height={600} title="Репутация корабля">
      <Window.Content scrollable>
        <FreightStandings reputation={data.reputation} />
      </Window.Content>
    </Window>
  );
};
