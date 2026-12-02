import { describe, expect, it } from 'vitest';
import {
  bandChanges,
  bestIndex,
  kalman1d,
  logspace,
  noiseBand,
  simulateStream,
  steadyStateGain,
  sweepQ,
  timeTo90,
} from '../src/lib/kalman';
import { PEAK_HOURS, peakFor } from '../src/lib/peakHours';

describe('kalman1d', () => {
  it('follows the hand-worked first steps', () => {
    // R = 9, Q = 1. Step 1: P = 9 + 1 = 10, K = 10/19, x stays 40, P = 90/19.
    // Step 2: P = 90/19 + 1 = 109/19, K = 109/280, x = 40 + 109/280 * (50 - 40).
    const est = kalman1d([40, 50], 1, 9);
    expect(est[0]).toBeCloseTo(40, 10);
    expect(est[1]).toBeCloseTo(40 + (109 / 280) * 10, 10);
  });

  it('settles to the steady-state gain', () => {
    const Q = 0.01;
    const R = 9;
    const K = steadyStateGain(Q, R);
    // Feed a 1 dB step after the gain has settled: the first move is K dB.
    const z = [...new Array(2000).fill(0), 1];
    const est = kalman1d(z, Q, R);
    expect(est[est.length - 1]).toBeCloseTo(K, 6);
  });

  it('returns an empty array for no readings', () => {
    expect(kalman1d([], 1, 1)).toEqual([]);
  });
});

describe('noise bands', () => {
  it('uses 45 and 60 dB like the MATLAB noiseBand', () => {
    expect(noiseBand(44.9)).toBe(0);
    expect(noiseBand(45)).toBe(1);
    expect(noiseBand(60)).toBe(1);
    expect(noiseBand(60.1)).toBe(2);
    expect(bandChanges([44, 46, 44, 61])).toBe(3);
  });
});

describe('floor 7 simulation', () => {
  const floor7 = peakFor(7)!;
  const stream = simulateStream(PEAK_HOURS, floor7.noise_db);
  const rows = sweepQ(stream);
  const best = rows[bestIndex(rows)];

  it('covers 7:00 to 23:59 every 10 s', () => {
    expect(stream.t.length).toBe(17 * 360);
    expect(stream.hoursSimulated).toBe(17);
  });

  it('sweeps 25 values of Q from 1e-4 to 1', () => {
    expect(rows).toHaveLength(25);
    expect(rows[0].Q).toBeCloseTo(1e-4, 12);
    expect(rows[24].Q).toBeCloseTo(1, 12);
    expect(logspace(0, 2, 3)).toEqual([1, 10, 100]);
  });

  it('beats the raw readings on error and flicker', () => {
    const rawFlips = bandChanges(stream.measDb) / stream.hoursSimulated;
    expect(best.rmsErr).toBeLessThan(1); // raw readings are about 3 dB off
    expect(best.flipsPerHour).toBeLessThan(rawFlips / 10);
  });

  it('bigger Q reacts faster to a jump', () => {
    expect(timeTo90(1, 9)!).toBeLessThan(timeTo90(0.001, 9)!);
  });
});
