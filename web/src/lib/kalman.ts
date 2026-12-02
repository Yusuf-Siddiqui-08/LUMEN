/**
 * Browser port of section 5 of matlab/run_lumen_peak_hours.m: a 1D Kalman filter
 * that smooths the live noise reading so the Quiet / Low chatter / Social label
 * does not flicker. Same model, same Q sweep and same three scores as the MATLAB
 * code. The random numbers differ from MATLAB's rng(1), so the values are close
 * to, not identical with, what MATLAB prints.
 */
import { QUIET_MAX_DB, SOCIAL_MIN_DB } from './noiseBands';

/**
 * 1D Kalman filter. Matches kalman1d(z, Q, R) in the MATLAB file line for line.
 * [S6] R. E. Kalman, "A new approach to linear filtering and prediction problems," 1960.
 * [S7] G. Welch and G. Bishop, "An introduction to the Kalman filter," 2006.
 */
export function kalman1d(z: readonly number[], Q: number, R: number): number[] {
  const est = new Array<number>(z.length);
  if (z.length === 0) return est;
  let x = z[0]; // start at the first reading
  let P = R; // and trust it as much as one reading
  for (let k = 0; k < z.length; k++) {
    P = P + Q; // predict: the level may have moved
    const K = P / (P + R); // Kalman gain: how much to trust the new reading
    x = x + K * (z[k] - x); // update the guess toward the reading
    P = (1 - K) * P; // less unsure after using the reading
    est[k] = x;
  }
  return est;
}

/**
 * Gain the filter settles to: solves P = (P + Q)R / (P + Q + R).
 * [S6] R. E. Kalman, 1960; [S7] G. Welch and G. Bishop, "An introduction to the Kalman filter," 2006.
 */
export function steadyStateGain(Q: number, R: number): number {
  const pPrior = (Q + Math.sqrt(Q * Q + 4 * Q * R)) / 2;
  return pPrior / (pPrior + R);
}

/** Screen band: 0 Quiet under 45 dB, 1 Low chatter 45 to 60 dB, 2 Social over 60 dB (edges from noiseBands.ts). */
export function noiseBand(db: number): 0 | 1 | 2 {
  return ((db >= QUIET_MAX_DB ? 1 : 0) + (db > SOCIAL_MIN_DB ? 1 : 0)) as 0 | 1 | 2;
}

/** Number of times the band changes along a series. */
export function bandChanges(series: readonly number[]): number {
  let n = 0;
  for (let i = 1; i < series.length; i++) if (noiseBand(series[i]) !== noiseBand(series[i - 1])) n++;
  return n;
}

export function rms(a: readonly number[], b: readonly number[]): number {
  let s = 0;
  for (let i = 0; i < a.length; i++) s += (a[i] - b[i]) ** 2;
  return Math.sqrt(s / a.length);
}

/** MATLAB logspace(a, b, n). */
export function logspace(a: number, b: number, n: number): number[] {
  return Array.from({ length: n }, (_, i) => 10 ** (a + ((b - a) * i) / (n - 1)));
}

/** Seconds for the filter to show 90% of a sudden 10 dB jump (null if it never does in 2.5 h). */
export function timeTo90(Q: number, R: number, dt = 10): number | null {
  const stepIn = [...new Array(300).fill(0), ...new Array(900).fill(10)];
  const out = kalman1d(stepIn, Q, R);
  for (let j = 300; j < out.length; j++) if (out[j] >= 9) return (j - 299) * dt;
  return null;
}

/**
 * Small seeded generator (mulberry32) plus Box-Muller, so every visitor sees the same stream.
 * Box-Muller: [S23] G. E. P. Box and M. E. Muller, "A note on the generation of random normal
 * deviates," 1958. mulberry32 has no formal published source.
 */
export function seededNormal(seed: number): () => number {
  let a = seed >>> 0;
  const uniform = () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
  return () => {
    const u = Math.max(uniform(), 1e-12);
    return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * uniform());
  };
}

/** MATLAB interp1(x, y, xq, 'linear', 'extrap') for increasing x. */
export function interpLinear(x: readonly number[], y: readonly number[], xq: number): number {
  let i = 0;
  if (xq >= x[x.length - 1]) i = x.length - 2;
  else while (i < x.length - 2 && xq > x[i + 1]) i++;
  const t = (xq - x[i]) / (x[i + 1] - x[i]);
  return y[i] + t * (y[i + 1] - y[i]);
}

export interface NoiseStream {
  /** Time of each reading in hours of the day (7.0 to 23.997). */
  t: number[];
  trueDb: number[];
  measDb: number[];
  dt: number;
  sigma: number;
  hoursSimulated: number;
}

/** Simulated 10 s mic stream built from a floor's hourly Leq, like the MATLAB section. */
export function simulateStream(
  hours: readonly number[],
  hourlyLeq: readonly number[],
  sigma = 3,
  dt = 10,
  seed = 1,
): NoiseStream {
  const randn = seededNormal(seed);
  const mid = hours.map((h) => h + 0.5);
  const t: number[] = [];
  const trueDb: number[] = [];
  const measDb: number[] = [];
  for (let s = hours[0] * 3600; s <= hours[hours.length - 1] * 3600 + 3599; s += dt) {
    const h = s / 3600;
    const level = interpLinear(mid, hourlyLeq, h);
    t.push(h);
    trueDb.push(level);
    measDb.push(level + sigma * randn());
  }
  return { t, trueDb, measDb, dt, sigma, hoursSimulated: (t.length * dt) / 3600 };
}

export interface SweepRow {
  Q: number;
  rmsErr: number;
  flipsPerHour: number;
  t90: number | null;
}

/** Try each Q and score it the three ways the MATLAB code does. */
export function sweepQ(stream: NoiseStream, Qs: readonly number[] = logspace(-4, 0, 25)): SweepRow[] {
  const R = stream.sigma ** 2;
  return Qs.map((Q) => {
    const est = kalman1d(stream.measDb, Q, R);
    return {
      Q,
      rmsErr: rms(est, stream.trueDb),
      flipsPerHour: bandChanges(est) / stream.hoursSimulated,
      t90: timeTo90(Q, R, stream.dt),
    };
  });
}

/** Index of the lowest RMS error (first match on ties), as MATLAB's min() returns. */
export function bestIndex(rows: readonly SweepRow[]): number {
  let best = 0;
  for (let i = 1; i < rows.length; i++) if (rows[i].rmsErr < rows[best].rmsErr) best = i;
  return best;
}
