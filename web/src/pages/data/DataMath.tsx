import type { CSSProperties, ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { CitationScope, Cite, References } from '../../components/Citations';
import { Wordmark } from '../../components/Logo';
import { useDocumentTitle } from '../../lib/hooks';
import {
  bandChanges,
  bestIndex,
  kalman1d,
  rms,
  simulateStream,
  sweepQ,
} from '../../lib/kalman';
import { BLUE, GOLD, GREEN, MONO, MUTED, RED_TEXT } from '../../lib/logic';
import { formatHour, PEAK_HOURS, PEAK_HOURS_DATA, peakFor } from '../../lib/peakHours';
import { DataFlowDiagram, EnergyVisual, KalmanPicture } from './MathVisuals';

/* ---------- shared styles (same look as the hardware page) ---------- */

// Buttons and links are at least 44 px tall: [S33] W3C, "Understanding SC 2.5.5: Target size
// (Level AAA)," Understanding WCAG 2.1, n.d. Inline [n] citation links are exempt.
const navLink = {
  display: 'inline-flex',
  alignItems: 'center',
  minHeight: 44,
  padding: '0 14px',
  borderRadius: 10,
  fontWeight: 700,
  fontSize: 15,
  textDecoration: 'none',
} as const;

const eyebrow: CSSProperties = { fontFamily: MONO, fontSize: 13, letterSpacing: '0.14em', color: GOLD };
const h2: CSSProperties = { margin: 0, fontSize: 'clamp(2rem, 4vw, 3rem)', fontWeight: 900, lineHeight: 1.05 };
const lead: CSSProperties = { margin: 0, fontSize: '1.0625rem', lineHeight: 1.6, color: MUTED };
const card: CSSProperties = {
  flex: '1 1 260px',
  minWidth: 0,
  display: 'flex',
  flexDirection: 'column',
  gap: 6,
  padding: 18,
  background: '#0A2150',
  border: '1px solid rgba(117,173,234,0.22)',
  borderRadius: 14,
};
const cardText: CSSProperties = { fontSize: 14, lineHeight: 1.55, color: MUTED };
const monoSmall: CSSProperties = { fontFamily: MONO, fontSize: 12, letterSpacing: '0.08em', color: MUTED };
const codeBlock: CSSProperties = {
  margin: 0,
  padding: 16,
  borderRadius: 14,
  background: '#071A40',
  border: '1px solid rgba(117,173,234,0.18)',
  color: '#DDE6F7',
  fontFamily: MONO,
  fontSize: 13,
  lineHeight: 1.6,
  overflowX: 'auto',
  whiteSpace: 'pre',
  fontVariantLigatures: 'none',
};

function Section({ id, num, title, heading, children }: { id: string; num: string; title: string; heading: string; children: ReactNode }) {
  return (
    <section id={id} aria-labelledby={`${id}-h`} style={{ paddingTop: 80, display: 'flex', flexDirection: 'column', gap: 24 }}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12, maxWidth: '52rem' }}>
        <span style={eyebrow}>{`${num} · ${title}`}</span>
        <h2 id={`${id}-h`} style={h2}>
          {heading}
        </h2>
      </div>
      {children}
    </section>
  );
}

/** A displayed equation with a short caption saying what it means in words. */
function Formula({ children, note }: { children: ReactNode; note?: ReactNode }) {
  return (
    <figure style={{ margin: 0, display: 'flex', flexDirection: 'column', gap: 8 }}>
      <div
        className="math"
        style={{
          padding: '18px 20px',
          borderRadius: 14,
          background: '#122851',
          border: '1px solid rgba(117,173,234,0.25)',
          fontFamily: "'Cambria Math', 'STIX Two Math', 'Times New Roman', serif",
          fontSize: 'clamp(1.05rem, 2.4vw, 1.35rem)',
          lineHeight: 1.7,
          overflowX: 'auto',
          whiteSpace: 'nowrap',
        }}
      >
        {children}
      </div>
      {note && <figcaption style={{ fontSize: 14, lineHeight: 1.5, color: MUTED }}>{note}</figcaption>}
    </figure>
  );
}

function Card({ title, children }: { title: string; children: ReactNode }) {
  return (
    <div style={card}>
      <b style={{ fontSize: 16 }}>{title}</b>
      <span style={cardText}>{children}</span>
    </div>
  );
}

function Stat({ label, value, sub, color = '#FFFFFF' }: { label: string; value: string; sub?: string; color?: string }) {
  return (
    <div style={{ ...card, flex: '1 1 160px', gap: 4 }}>
      <span style={monoSmall}>{label}</span>
      <span style={{ fontSize: 28, fontWeight: 900, color, fontVariantNumeric: 'tabular-nums' }}>{value}</span>
      {sub && <span style={{ fontSize: 13, color: MUTED }}>{sub}</span>}
    </div>
  );
}

/** Labels a team decision that has no outside source. */
const DesignChoice = ({ children = 'Design choice.' }: { children?: ReactNode }) => (
  <i style={{ color: '#9FB3DA' }}> {children}</i>
);

const Row = ({ children }: { children: ReactNode }) => <div style={{ display: 'flex', flexWrap: 'wrap', gap: 12 }}>{children}</div>;

/* ---------- Kalman simulation (browser re-run of MATLAB section 5) ---------- */

const KALMAN_FLOOR = 7;
const SIGMA = 3;
const R_VAR = SIGMA ** 2;
const floor7 = peakFor(KALMAN_FLOOR);
const STREAM = floor7 ? simulateStream(PEAK_HOURS, floor7.noise_db, SIGMA) : null;
const SWEEP = STREAM ? sweepQ(STREAM) : [];
const BEST = SWEEP.length ? bestIndex(SWEEP) : 0;
const RAW_RMS = STREAM ? rms(STREAM.measDb, STREAM.trueDb) : 0;
const RAW_FLIPS = STREAM ? bandChanges(STREAM.measDb) / STREAM.hoursSimulated : 0;

const fmtMin = (s: number | null) => (s == null ? 'over 2.5 hours' : `${Math.round(s / 60)} minutes`);

/** Raw vs smooth around midday, plus the two numbers that matter. */
function KalmanDemo() {
  if (!STREAM || SWEEP.length === 0) return null;
  const smooth = kalman1d(STREAM.measDb, SWEEP[BEST].Q, R_VAR);
  // 11 AM to 1 PM, every 3rd reading so the dots stay readable
  const idx = STREAM.t.map((h, i) => (h >= 11 && h < 13 && i % 3 === 0 ? i : -1)).filter((i) => i >= 0);
  return (
    <figure style={{ margin: 0, display: 'flex', flexDirection: 'column', gap: 12 }}>
      <KalmanPicture t={idx.map((i) => STREAM.t[i])} raw={idx.map((i) => STREAM.measDb[i])} smooth={idx.map((i) => smooth[i])} />
      <Row>
        <Stat label="SCREEN LABEL CHANGES PER HOUR" value={`${RAW_FLIPS.toFixed(0)} → ${SWEEP[BEST].flipsPerHour.toFixed(1)}`} sub="raw readings → with the filter" color={GREEN} />
        <Stat label="AVERAGE ERROR" value={`${RAW_RMS.toFixed(1)} → ${SWEEP[BEST].rmsErr.toFixed(1)} dB`} sub="raw readings → with the filter" color={GOLD} />
      </Row>
      <figcaption style={{ fontSize: 14, lineHeight: 1.5, color: MUTED }}>
        Floor {KALMAN_FLOOR}, 11 AM to 1 PM, simulated readings every 10 s. Re-computed in your browser: the random noise comes from the Box–Muller
        transform, <i>z</i> = √(−2 ln <i>u</i>
        <sub>1</sub>) cos(2π <i>u</i>
        <sub>2</sub>)
        <Cite k="S23" />, fed by a small seeded uniform generator (mulberry32, which has no formal published source). So the numbers are close to (not
        exactly) what MATLAB prints.
      </figcaption>
    </figure>
  );
}

/* ---------- page ---------- */

const floorNums = Object.keys(PEAK_HOURS_DATA.floors)
  .map(Number)
  .sort((a, b) => b - a);

export default function DataMath() {
  useDocumentTitle('LUMEN · How it works: Data + math');
  const best = SWEEP[BEST];
  const pills: [string, string][] = [
    ['load', '01 Load + filter'],
    ['traffic', '02 Foot traffic'],
    ['leq', '03 Noise (Leq)'],
    ['trends', '04 Gaps + trends'],
    ['regression', '05 Noise vs people'],
    ['kalman', '06 Kalman filter'],
    ['site', '07 Onto the site'],
  ];

  return (
    <div className="grid-bg">
      <a className="skip-link" href="#top">
        Skip to content
      </a>
      <div className="page" style={{ paddingBottom: 64 }}>
        <header
          className="site-header"
          style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', justifyContent: 'space-between', gap: 16, padding: '24px 0' }}
        >
          <Link to="/" aria-label="LUMEN home" style={{ textDecoration: 'none' }}>
            <Wordmark />
          </Link>
          <nav aria-label="Site" style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 4 }}>
            <Link className="nav-link" to="/" style={{ ...navLink, color: '#FFFFFF' }}>
              Live floors
            </Link>
            <Link className="nav-link" to="/hardware" style={{ ...navLink, color: '#FFFFFF' }}>
              How it works: Hardware
            </Link>
            <a href="#top" aria-current="page" style={{ ...navLink, color: '#0B1B3A', background: GOLD }}>
              How it works: Data + math
            </a>
          </nav>
        </header>

        <main>
          <CitationScope>
            <section id="top" style={{ padding: '40px 0 8px', display: 'flex', flexDirection: 'column', gap: 18, maxWidth: '56rem' }}>
              <span style={eyebrow}>HOW IT WORKS: DATA + MATH</span>
              <h1 style={{ margin: 0, fontSize: 'clamp(2.5rem, 5.4vw, 4.5rem)', fontWeight: 900, lineHeight: 1.02, letterSpacing: '-0.015em' }}>
                From raw sensor logs to the charts you see.
              </h1>
              <p style={{ margin: 0, fontSize: '1.1875rem', lineHeight: 1.55, color: MUTED }}>
                Every peak-hour chart on this site comes from one MATLAB file, <code style={{ fontFamily: MONO }}>matlab/run_lumen_peak_hours.m</code>. It
                reads the server's snapshot log, works out a typical weekday for each floor, saves the numbers the site reads and draws the graphs. Its last
                section tests a Kalman filter for the live noise reading. This page walks through every step and the math behind it.
              </p>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10 }}>
                {[
                  `${PEAK_HOURS_DATA.pipeline?.sample_count ?? '?'} snapshots used`,
                  `${floorNums.length} floors · ${PEAK_HOURS.length} hours each`,
                  PEAK_HOURS_DATA.source === 'measured' ? 'Measured data' : 'Sample data for now',
                  'Energy-averaged noise',
                ].map((t) => (
                  <span key={t} style={{ padding: '8px 12px', borderRadius: 10, background: '#122851', border: '1px solid rgba(117,173,234,0.25)', fontFamily: MONO, fontSize: 13 }}>
                    {t}
                  </span>
                ))}
              </div>
            </section>

            <nav aria-label="On this page" style={{ marginTop: 32, display: 'flex', flexWrap: 'wrap', gap: 8 }}>
              {pills.map(([id, text]) => (
                <a
                  key={id}
                  href={`#${id}`}
                  style={{ display: 'inline-flex', alignItems: 'center', minHeight: 44, padding: '0 14px', borderRadius: 999, background: '#19356B', color: '#FFFFFF', textDecoration: 'none', fontWeight: 700, fontSize: 14 }}
                >
                  {text}
                </a>
              ))}
            </nav>

            {/* 01 */}
            <Section id="load" num="01" title="LOAD + FILTER" heading="Only the rows that describe a normal weekday.">
              <p style={{ ...lead, maxWidth: '52rem' }}>
                The server saves one snapshot per floor per minute. MATLAB reads them from the live database (<code style={{ fontFamily: MONO }}>server/data/lumen.db</code>
                ), an exported <code style={{ fontFamily: MONO }}>snapshots.csv</code>, or the built-in 5-weekday sample, in that order. Each row has the time, the floor,
                people on the floor, seats free, capacity, the noise level and whether the floor was stale.
              </p>
              <pre tabIndex={0} style={codeBlock}>
                {'minute,floor,on_floor,seats_free,capacity,noise_db,stale\n2026-11-16T15:30Z,7,22,38,60,44.1,0'}
              </pre>
              <Row>
                <Card title="1 · UTC to Toronto time">
                  Times are saved in UTC. MATLAB converts each to America/Toronto so "noon" means noon in the SLC, daylight saving included.
                  <DesignChoice />
                </Card>
                <Card title="2 · Weekdays, 7 AM to 11 PM">
                  Weekends and night hours are dropped. They would drag down a "typical weekday" average.
                  <DesignChoice />
                </Card>
                <Card title="3 · No broken sensors">
                  Rows marked stale (the floor stopped reporting) or with no count are dropped, and so are floors not in the config.
                </Card>
                <Card title="4 · Group by floor and hour">
                  Every remaining row lands in one bucket: floor f, hour h. That gives 7 floors × 17 hours = 119 buckets.
                </Card>
              </Row>
            </Section>

            {/* 02 */}
            <Section id="traffic" num="02" title="FOOT TRAFFIC" heading="People per hour: an average that cannot overflow.">
              <Formula
                note={
                  <>
                    For floor <i>f</i> and hour <i>h</i>: clamp every count between 0 and the seat count, take the mean of the <i>N</i> rows in that bucket, round to a
                    whole person.
                  </>
                }
              >
                <i>people</i>
                <sub>f,h</sub> = round( <span style={{ fontSize: '1.2em' }}>(1/</span>
                <i>N</i>) Σ<sub>i</sub> min( max( <i>on_floor</i>
                <sub>i</sub>, 0 ), <i>capacity</i>
                <sub>f</sub> ) )
              </Formula>
              <Row>
                <Card title="Why clamp?">
                  A missed beam break can make a raw count dip below 0 or overshoot the seats for a minute. Clamping stops one bad minute from skewing the hour.
                  <DesignChoice />
                </Card>
                <Card title="Peak hour">
                  The hour with the largest value. Peak use = 100 × peak people ÷ capacity, the % full shown on each floor's graph.
                </Card>
                <Card title="Seat colours on the bars">
                  10 or more free seats is green, 1 to 9 is gold, 0 is red. The same rule as the live floor tiles.
                  <DesignChoice />
                </Card>
              </Row>
            </Section>

            {/* 03 */}
            <Section id="leq" num="03" title="NOISE · ENERGY AVERAGE" heading="You can't average decibels the normal way.">
              <p style={{ ...lead, maxWidth: '52rem' }}>
                Decibels are a log scale: every +10 dB is 10 times the sound energy. A plain average would let quiet minutes hide loud ones. So MATLAB turns each
                reading back into energy, averages that, and turns the result back into decibels. This is the <b>equivalent continuous sound level</b>, L
                <sub>eq</sub>
                <Cite k="S1" />: the steady level that carries the same sound energy as the varying levels over the same time
                <Cite k="S2" />. Sound level meters report this kind of time-averaged level
                <Cite k="S5" />.
              </p>
              <Formula
                note={
                  <>
                    The form for <i>N</i> equally spaced readings
                    <Cite k="S3" />. Readings under 20 dB or over 110 dB are thrown out first as sensor glitches.
                    <DesignChoice>The 20 and 110 dB limits are a design choice.</DesignChoice>
                  </>
                }
              >
                <i>L</i>
                <sub>eq</sub> = 10 · log<sub>10</sub>( (1/<i>N</i>) Σ<sub>i</sub> 10<sup>
                  <i>dB</i>
                  <sub>i</sub> / 10
                </sup>{' '}
                )
              </Formula>
              <EnergyVisual />
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 12 }}>
                <div style={{ ...card, flex: '1 1 320px' }}>
                  <span style={monoSmall}>WORKED EXAMPLE · TWO READINGS, 40 dB AND 60 dB</span>
                  <span style={{ fontSize: 15, lineHeight: 1.8 }}>
                    Plain average: (40 + 60) / 2 = <b>50 dB</b>
                    <br />
                    Energy: 10<sup>4</sup> = 10,000 and 10<sup>6</sup> = 1,000,000
                    <br />
                    Mean energy: 505,000
                    <br />
                    L<sub>eq</sub> = 10 · log<sub>10</sub>(505,000) = <b style={{ color: GOLD }}>57.0 dB</b>
                  </span>
                  <span style={cardText}>
                    Half the time at 60 dB sounds like a loud hour, and L<sub>eq</sub> says so. The plain average would have called it moderate.
                  </span>
                  <span style={cardText}>
                    L<sub>eq</sub> is not the plain average. The two agree only when the readings vary by under about 5 dB: 20, 50 and 80 dB average to 50 dB but
                    give an L<sub>eq</sub> of 75 dB
                    <Cite k="S4" />.
                  </span>
                </div>
                <div style={{ ...card, flex: '1 1 320px' }}>
                  <span style={monoSmall}>BANDS USED ON THE CHARTS</span>
                  <span style={{ fontSize: 15, lineHeight: 1.9 }}>
                    <b style={{ color: GREEN }}>Quiet</b> · under 45 dB
                    <Cite k="S18" />
                    <br />
                    <b style={{ color: GOLD }}>Low chatter</b> · 45 to 60 dB
                    <br />
                    <b style={{ color: RED_TEXT }}>Social</b> · over 60 dB
                    <Cite k="S19" />
                  </span>
                  <span style={cardText}>
                    45 dB is the indoor level EPA identified for conversation, sleep and work
                    <Cite k="S18" />. For scale: a library reading room is about 40 dB, normal conversation about 60 dB
                    <Cite k="S19" />.
                  </span>
                </div>
              </div>
            </Section>

            {/* 04 */}
            <Section id="trends" num="04" title="GAPS + TRENDS" heading="Fill the holes, then smooth the shape.">
              <Row>
                <div style={{ ...card, flex: '1 1 380px', gap: 12 }}>
                  <b style={{ fontSize: 18 }}>Missing hours: straight-line fill</b>
                  <span style={cardText}>
                    If an hour had no usable rows, MATLAB's <code style={{ fontFamily: MONO }}>fillmissing(x, 'linear', 'EndValues', 'nearest')</code> draws a
                    straight line between the neighbouring hours. A gap at the start or end copies the nearest hour
                    <Cite k="S37" />. The script prints a warning so a gap is never hidden. A floor with no data at all falls back to 0 people and 45 dB.
                    <DesignChoice>That fallback is a design choice.</DesignChoice>
                  </span>
                  <Formula>
                    <i>x</i>
                    <sub>h</sub> = <i>x</i>
                    <sub>a</sub> + (<i>x</i>
                    <sub>b</sub> − <i>x</i>
                    <sub>a</sub>) · (<i>h</i> − <i>a</i>) / (<i>b</i> − <i>a</i>)
                  </Formula>
                </div>
                <div style={{ ...card, flex: '1 1 380px', gap: 12 }}>
                  <b style={{ fontSize: 18 }}>Dashed trend line: 3-hour moving mean</b>
                  <span style={cardText}>
                    <code style={{ fontFamily: MONO }}>movmean(x, 3)</code> averages each hour with the hour before and after. At 7 AM and 11 PM there is only one
                    neighbour, so it averages two values
                    <Cite k="S20" />. This is the dashed line on both charts, and the site checks it with the same rule in TypeScript.
                  </span>
                  <Formula>
                    <i>trend</i>
                    <sub>h</sub> = (<i>x</i>
                    <sub>h−1</sub> + <i>x</i>
                    <sub>h</sub> + <i>x</i>
                    <sub>h+1</sub>) / 3
                  </Formula>
                </div>
              </Row>
            </Section>

            {/* 05 */}
            <Section id="regression" num="05" title="NOISE VS PEOPLE" heading="Does a floor get louder as it fills up?">
              <p style={{ ...lead, maxWidth: '52rem' }}>
                For each floor MATLAB lines up the 17 hourly people counts against the 17 hourly noise levels and asks two questions with{' '}
                <code style={{ fontFamily: MONO }}>corrcoef</code> and <code style={{ fontFamily: MONO }}>polyfit</code>.
              </p>
              <Row>
                <div style={{ ...card, flex: '1 1 380px', gap: 12 }}>
                  <b style={{ fontSize: 18 }}>How tightly linked? R²</b>
                  <Formula>
                    <i>r</i> = Σ(<i>p</i>
                    <sub>h</sub> − <i>p̄</i>)(<i>n</i>
                    <sub>h</sub> − <i>n̄</i>) / √( Σ(<i>p</i>
                    <sub>h</sub> − <i>p̄</i>)² · Σ(<i>n</i>
                    <sub>h</sub> − <i>n̄</i>)² ), &nbsp; <i>R</i>² = <i>r</i>²
                  </Formula>
                  <span style={cardText}>
                    <i>r</i> is Pearson's correlation coefficient and R² = <i>r</i>²
                    <Cite k="S22" />. <i>p</i> is people, <i>n</i> is noise. R² = 1 means noise rises in perfect step with people. R² = 0 means no straight-line
                    link.
                  </span>
                </div>
                <div style={{ ...card, flex: '1 1 380px', gap: 12 }}>
                  <b style={{ fontSize: 18 }}>How much louder per person? The slope</b>
                  <Formula>
                    <i>n</i> ≈ <i>a</i> + <i>b</i> · <i>p</i>, &nbsp; <i>b</i> = Σ(<i>p</i>
                    <sub>h</sub> − <i>p̄</i>)(<i>n</i>
                    <sub>h</sub> − <i>n̄</i>) / Σ(<i>p</i>
                    <sub>h</sub> − <i>p̄</i>)²
                  </Formula>
                  <span style={cardText}>
                    <code style={{ fontFamily: MONO }}>polyfit(people, noise, 1)</code> finds the least-squares line
                    <Cite k="S21" />. Its slope <i>b</i> is the extra dB for each extra person.
                  </span>
                </div>
              </Row>
              <div style={{ overflowX: 'auto', borderRadius: 14, border: '1px solid rgba(117,173,234,0.22)' }} tabIndex={0}>
                <table style={{ width: '100%', borderCollapse: 'collapse', fontSize: 14, minWidth: 560 }}>
                  <caption className="sr-only">MATLAB results per floor from peakHours.json</caption>
                  <thead>
                    <tr style={{ background: '#122851', textAlign: 'left' }}>
                      {['Floor', 'Busiest', 'Peak use', 'Quietest', 'R²', 'dB per person'].map((t) => (
                        <th key={t} scope="col" style={{ padding: '10px 14px', fontFamily: MONO, fontSize: 12, letterSpacing: '0.06em', color: MUTED, fontWeight: 700 }}>
                          {t}
                        </th>
                      ))}
                    </tr>
                  </thead>
                  <tbody>
                    {floorNums.map((f) => {
                      const m = peakFor(f)?.matlab;
                      if (!m) return null;
                      return (
                        <tr key={f} style={{ borderTop: '1px solid rgba(117,173,234,0.14)', background: '#0A2150' }}>
                          <th scope="row" style={{ padding: '10px 14px', textAlign: 'left' }}>
                            Floor {f}
                          </th>
                          <td style={{ padding: '10px 14px' }}>{formatHour(m.peak_hour)}</td>
                          <td style={{ padding: '10px 14px', fontVariantNumeric: 'tabular-nums' }}>{m.peak_utilization_pct}%</td>
                          <td style={{ padding: '10px 14px' }}>
                            {formatHour(m.quietest_hour)} · {m.quietest_db} dB
                          </td>
                          <td style={{ padding: '10px 14px', fontVariantNumeric: 'tabular-nums' }}>{m.traffic_noise_r2.toFixed(3)}</td>
                          <td style={{ padding: '10px 14px', fontVariantNumeric: 'tabular-nums' }}>+{m.noise_slope_db_per_person.toFixed(3)}</td>
                        </tr>
                      );
                    })}
                  </tbody>
                </table>
              </div>
              <p style={{ ...cardText, margin: 0, maxWidth: '52rem' }}>
                {PEAK_HOURS_DATA.source === 'measured'
                  ? 'These numbers come from measured sensor logs.'
                  : 'These numbers come from the sample log, which was made up to look like a weekday, so the near-perfect R² mostly shows the method works. Real logs will be noisier.'}{' '}
                A high R² also does not prove that people cause the noise on its own: both follow the same daily rhythm.
              </p>
            </Section>

            {/* 06 */}
            <Section id="kalman" num="06" title="KALMAN FILTER" heading="A steady noise label from jumpy readings.">
              <p style={{ ...lead, maxWidth: '52rem' }}>
                The live screens get a new noise reading every 10 seconds, and single readings jump around by a few dB. On a floor sitting near a band edge, the
                label would flip between Quiet and Low chatter many times an hour. A Kalman filter keeps a running best guess of the true level and only moves it as
                far as the evidence supports.
              </p>

              <Row>
                <div style={{ ...card, flex: '1 1 380px', gap: 12 }}>
                  <b style={{ fontSize: 18 }}>The model</b>
                  <Formula
                    note={
                      <>
                        The true level <i>x</i> drifts a little between readings (a random walk). Each reading <i>z</i> is the true level plus mic noise
                        <Cite k={['S6', 'S7']} />.
                      </>
                    }
                  >
                    <i>x</i>
                    <sub>k</sub> = <i>x</i>
                    <sub>k−1</sub> + <i>w</i>
                    <sub>k</sub>, &nbsp; <i>w</i> ~ 𝒩(0, <i>Q</i>)
                    <br />
                    <i>z</i>
                    <sub>k</sub> = <i>x</i>
                    <sub>k</sub> + <i>v</i>
                    <sub>k</sub>, &nbsp; <i>v</i> ~ 𝒩(0, <i>R</i>)
                  </Formula>
                </div>
                <div style={{ ...card, flex: '1 1 380px', gap: 12 }}>
                  <b style={{ fontSize: 18 }}>Two knobs</b>
                  <span style={cardText}>
                    <b style={{ color: '#FFFFFF' }}>R</b>, measurement noise: how much one reading misses by. We assume a spread of σ = {SIGMA} dB, so R = σ² = {R_VAR}{' '}
                    dB². Once the mics are installed this becomes their measured spread.
                  </span>
                  <span style={cardText}>
                    <b style={{ color: '#FFFFFF' }}>Q</b>, process noise: how far the true level can move in 10 s. Small Q trusts the running guess (smooth, slow).
                    Large Q trusts each new reading (fast, jumpy). Q is the setting we tune.
                  </span>
                </div>
              </Row>

              <div style={{ ...card, flex: 'none', gap: 14 }}>
                <b style={{ fontSize: 18 }}>Each 10 s reading, four lines of math</b>
                <div style={{ display: 'flex', flexWrap: 'wrap', gap: 12 }}>
                  {[
                    [
                      '1 · PREDICT',
                      <>
                        <i>P</i> ← <i>P</i> + <i>Q</i>
                      </>,
                      'The level may have moved, so we are less sure.',
                    ],
                    [
                      '2 · GAIN',
                      <>
                        <i>K</i> = <i>P</i> / (<i>P</i> + <i>R</i>)
                      </>,
                      'How much to trust the new reading, from 0 to 1.',
                    ],
                    [
                      '3 · UPDATE',
                      <>
                        <i>x</i> ← <i>x</i> + <i>K</i> (<i>z</i> − <i>x</i>)
                      </>,
                      'Move the guess part of the way toward the reading.',
                    ],
                    [
                      '4 · SHRINK',
                      <>
                        <i>P</i> ← (1 − <i>K</i>) <i>P</i>
                      </>,
                      'Using a reading makes us more sure.',
                    ],
                  ].map(([label, math, text]) => (
                    <div key={label as string} style={{ flex: '1 1 200px', display: 'flex', flexDirection: 'column', gap: 6, padding: 16, background: '#122851', borderRadius: 14 }}>
                      <span style={{ fontFamily: MONO, fontSize: 12, color: GOLD }}>{label}</span>
                      <span style={{ fontFamily: "'Cambria Math', 'STIX Two Math', 'Times New Roman', serif", fontSize: '1.25rem' }}>{math}</span>
                      <span style={{ fontSize: 14, lineHeight: 1.45, color: MUTED }}>{text}</span>
                    </div>
                  ))}
                </div>
                <span style={cardText}>
                  These are the Kalman filter's predict and update steps for a single number
                  <Cite k={['S6', 'S7']} />. <i>P</i> is how unsure the filter is (variance, dB²). It starts at the first reading with <i>P</i> = <i>R</i>. This is
                  the whole <code style={{ fontFamily: MONO }}>kalman1d</code> function in the MATLAB file.
                </span>
              </div>

              <Row>
                <div style={{ ...card, flex: '1 1 380px', gap: 12 }}>
                  <b style={{ fontSize: 18 }}>Where it settles</b>
                  <span style={cardText}>
                    After a minute or two <i>P</i> stops changing, so <i>K</i> becomes a constant. Solving <i>P</i> = (<i>P</i> + <i>Q</i>)<i>R</i> / (<i>P</i> +{' '}
                    <i>Q</i> + <i>R</i>) gives:
                  </span>
                  <Formula>
                    <i>P</i>
                    <sup>−</sup> = ( <i>Q</i> + √(<i>Q</i>² + 4<i>QR</i>) ) / 2, &nbsp; <i>K</i>
                    <sub>∞</sub> = <i>P</i>
                    <sup>−</sup> / (<i>P</i>
                    <sup>−</sup> + <i>R</i>)
                  </Formula>
                  <span style={cardText}>
                    This is the steady-state form of the gain equations
                    <Cite k="S7" />, and it is what <code style={{ fontFamily: MONO }}>steadyStateGain</code> in the browser code computes.
                  </span>
                  <span style={cardText}>
                    With a constant gain the filter is an exponential moving average. It "remembers" roughly the last 1/<i>K</i> readings, a time constant of about
                    10 s ÷ <i>K</i>.
                  </span>
                </div>
                <div style={{ ...card, flex: '1 1 380px', gap: 12 }}>
                  <b style={{ fontSize: 18 }}>How we picked Q</b>
                  <span style={cardText}>
                    Our log only has a snapshot every few minutes, so MATLAB builds a simulated 10 s stream for Floor {KALMAN_FLOOR}: it draws a smooth "true" curve
                    through the hourly L<sub>eq</sub> values with <code style={{ fontFamily: MONO }}>interp1</code> and adds random noise with σ = {SIGMA} dB (
                    <code style={{ fontFamily: MONO }}>rng(1)</code> so every run matches). Floor {KALMAN_FLOOR} sits right on the 45 dB Quiet line
                    <Cite k="S18" /> at midday, the worst case for flicker.
                  </span>
                  <span style={cardText}>
                    It then tries 25 values of Q from 0.0001 to 1 (<code style={{ fontFamily: MONO }}>logspace(-4, 0, 25)</code>) and scores each one three ways:
                  </span>
                  <ul style={{ margin: 0, paddingLeft: 20, ...cardText, display: 'flex', flexDirection: 'column', gap: 4 }}>
                    <li>
                      <b style={{ color: '#FFFFFF' }}>RMS error</b> = √(mean((estimate − true)²)), how close it gets
                    </li>
                    <li>
                      <b style={{ color: '#FFFFFF' }}>Label changes per hour</b>, how often the screen would flicker
                    </li>
                    <li>
                      <b style={{ color: '#FFFFFF' }}>Time to 90%</b> of a sudden 10 dB jump, how fast a real change shows
                    </li>
                  </ul>
                  <span style={cardText}>The Q with the lowest RMS error wins.</span>
                </div>
              </Row>

              <KalmanDemo />

              {best && (
                <div style={{ ...card, flex: 'none', gap: 10 }}>
                  <b style={{ fontSize: 18 }}>What the test shows</b>
                  <span style={cardText}>
                    The filter makes the label steady: it changes about {best.flipsPerHour.toFixed(1)} times an hour instead of {RAW_FLIPS.toFixed(0)}.
                  </span>
                  <span style={cardText}>
                    The catch is that it is slow: when a room suddenly gets louder, the screen takes about {fmtMin(best.t90)} to mostly catch up (90% of the way).
                  </span>
                </div>
              )}

              <Row>
                <Card title="Why the hourly Leq still uses raw readings">
                  L<sub>eq</sub> is an energy average, so it needs the loud moments. Smoothing first would shave off the peaks and make every hour look quieter
                  than it was. The filter is only for the live label.
                </Card>
                <Card title="Status: tested, not yet live">
                  The filter is tested in MATLAB on a simulated stream. The live screens today show the median of the floor's mics
                  <Cite k="S15" />. Once the mics are installed we
                  set σ to their measured spread, re-run section 5 and use the chosen Q on the screens.
                </Card>
              </Row>
            </Section>

            {/* 07 */}
            <Section id="site" num="07" title="ONTO THE SITE" heading="One JSON file connects MATLAB to the charts.">
              <p style={{ ...lead, maxWidth: '52rem' }}>
                MATLAB writes <code style={{ fontFamily: MONO }}>web/src/data/peakHours.json</code> with <code style={{ fontFamily: MONO }}>jsonencode</code>. The site
                reads it at build time and draws the two charts under each floor. The Kalman section does not change this file.
              </p>
              <DataFlowDiagram />
              <Row>
                <div style={{ flex: '1 1 340px', minWidth: 0, display: 'flex', flexDirection: 'column', gap: 8 }}>
                  <span style={monoSmall}>web/src/data/peakHours.json (shortened)</span>
                  <pre tabIndex={0} style={codeBlock}>
                    {`{
    "source": "${PEAK_HOURS_DATA.source}",
    "hours": [7, 8, ..., 23],
    "floors": {
      "7": {
        "people":   [${peakFor(7)?.people.slice(0, 3).join(', ')}, ...],
        "noise_db": [${peakFor(7)?.noise_db.slice(0, 3).join(', ')}, ...],
        "matlab": {
          "trend_people": [...],
          "trend_noise_db": [...],
          "peak_hour": ${peakFor(7)?.matlab?.peak_hour},
          "traffic_noise_r2": ${peakFor(7)?.matlab?.traffic_noise_r2},
          "noise_slope_db_per_person": ${peakFor(7)?.matlab?.noise_slope_db_per_person}
        }
      }
    }
  }`}
                  </pre>
                </div>
                <div style={{ flex: '1 1 340px', minWidth: 0, display: 'grid', alignContent: 'start', gap: 12 }}>
                  <Card title="people → Foot traffic chart">Bars coloured by seats free, with the trend_people dashed line.</Card>
                  <Card title="noise_db → Noise chart">
                    L<sub>eq</sub> line over the Quiet / Low chatter / Social bands, with the trend_noise_db line and the quietest hour marked.
                  </Card>
                  <Card title="Run it yourself">
                    <code style={{ fontFamily: MONO }}>npm run export:snapshots</code> to export live data, then in MATLAB{' '}
                    <code style={{ fontFamily: MONO }}>run('matlab/run_lumen_peak_hours.m')</code>. Rebuild the site to pick up the new JSON.
                  </Card>
                </div>
              </Row>
            </Section>

            <References />
          </CitationScope>
        </main>

        <footer
          style={{
            marginTop: 64,
            paddingTop: 24,
            borderTop: '1px solid rgba(117,173,234,0.2)',
            display: 'flex',
            flexWrap: 'wrap',
            justifyContent: 'space-between',
            alignItems: 'flex-start',
            gap: 16,
          }}
        >
          <div style={{ display: 'flex', flexDirection: 'column', gap: 6 }}>
            <span style={{ fontSize: 22, fontWeight: 900, color: BLUE, letterSpacing: '0.02em' }}>LUMEN</span>
            <span style={{ fontFamily: MONO, fontSize: 11, letterSpacing: '0.08em', color: MUTED }}>A STUDENT DESIGN CONCEPT FOR THE SLC · DATA + MATH</span>
          </div>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
            <Link
              to="/hardware"
              style={{ display: 'inline-flex', alignItems: 'center', minHeight: 44, padding: '0 18px', borderRadius: 10, border: '1px solid rgba(117,173,234,0.35)', color: '#FFFFFF', fontWeight: 700, fontSize: 15, textDecoration: 'none' }}
            >
              Hardware plan
            </Link>
            <Link
              to="/"
              style={{ display: 'inline-flex', alignItems: 'center', minHeight: 44, padding: '0 18px', borderRadius: 10, background: GOLD, color: '#0B1B3A', fontWeight: 900, fontSize: 15, textDecoration: 'none' }}
            >
              ← Back to live floors
            </Link>
          </div>
        </footer>
      </div>
    </div>
  );
}
