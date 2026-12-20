type Props = {
  /** Heading over the bar */
  title: string;
  /** Line under the bar, left of the percentage */
  caption?: string;
  /** Fraction of nominal capacity. An overloaded field may exceed one. */
  value: number;
  max?: number;
  segments?: number;
};

/** Phosphor progress bar of lit segments, shared by the ship consoles. */
export function SegmentedProgress({
  title,
  caption,
  value,
  max = 1,
  segments = 28,
}: Props) {
  const share = Math.min(max, Math.max(0, value));
  const lit = Math.round((share / max) * segments);
  const percent = Math.floor(share * 100 + Number.EPSILON * 100);
  return (
    <div
      className="SpaceNavigation__progress"
      role="progressbar"
      aria-label={title}
      aria-valuemin={0}
      aria-valuemax={max * 100}
      aria-valuenow={percent}
    >
      <div className="SpaceNavigation__progress-title">{title}</div>
      <div className="SpaceNavigation__progress-track">
        {Array.from({ length: segments }, (_, index) => (
          <span key={index} className={index < lit ? 'is-lit' : undefined} />
        ))}
      </div>
      <div className="SpaceNavigation__progress-foot">
        <span>{caption}</span>
        <span>{percent}%</span>
      </div>
    </div>
  );
}
