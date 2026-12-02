/**
 * The three simple diagrams on the Data + math page. Kept deliberately plain:
 * one idea per picture, big labels, no sliders.
 */
import type { CSSProperties } from 'react';
import { BLUE, GOLD, GREEN, LAVENDER, MONO, MUTED, RED_TEXT } from '../../lib/logic';

const svgStyle: CSSProperties = {
  width: '100%',
  height: 'auto',
  display: 'block',
  background: '#071A40',
  borderRadius: 14,
  border: '1px solid rgba(117,173,234,0.18)',
};

/** 40 dB + 60 dB: why the average is 57 dB, not 50 dB. */
export function EnergyVisual() {
  // Bar heights are the sound energy, scaled so 60 dB fills the chart.
  const bars = [
    { label: '40 dB', sub: 'quiet minute', h: 2, color: GREEN },
    { label: '60 dB', sub: 'loud minute', h: 120, color: RED_TEXT },
  ];
  return (
    <figure style={{ margin: 0, display: 'flex', flexDirection: 'column', gap: 8, maxWidth: 560 }}>
      <svg viewBox="0 0 480 230" role="img" aria-label="A 60 dB minute has 100 times the sound energy of a 40 dB minute, so the average of the two is 57 dB, not 50 dB." style={svgStyle}>
        <text x="24" y="28" fontSize="13" fill={MUTED} fontFamily={MONO}>
          HOW MUCH SOUND ENERGY
        </text>
        {bars.map((b, i) => (
          <g key={b.label}>
            <rect x={40 + i * 110} y={190 - b.h} width="70" height={b.h} rx="6" fill={b.color} />
            <text x={75 + i * 110} y={210} textAnchor="middle" fontSize="15" fontWeight="700" fill="#FFFFFF">
              {b.label}
            </text>
            <text x={75 + i * 110} y={180 - b.h} textAnchor="middle" fontSize="12" fill={MUTED}>
              {b.sub}
            </text>
          </g>
        ))}
        <text x="380" y="95" textAnchor="middle" fontSize="15" fill={MUTED}>
          Average is
        </text>
        <text x="380" y="135" textAnchor="middle" fontSize="38" fontWeight="900" fill={GOLD}>
          57 dB
        </text>
        <text x="380" y="162" textAnchor="middle" fontSize="15" fill={MUTED}>
          not 50 dB
        </text>
      </svg>
      <figcaption style={{ fontSize: 14, lineHeight: 1.5, color: MUTED }}>
        60 dB carries 100 times the sound energy of 40 dB, so the loud minute wins the average. That is how your ears hear it too.
      </figcaption>
    </figure>
  );
}

/** Jumpy raw readings vs the smooth Kalman line. Points come from the browser re-run of the MATLAB test. */
export function KalmanPicture({ t, raw, smooth }: { t: readonly number[]; raw: readonly number[]; smooth: readonly number[] }) {
  const W = 640;
  const H = 260;
  const pad = { l: 16, r: 16, t: 20, b: 20 };
  const t0 = t[0];
  const t1 = t[t.length - 1];
  const lo = Math.min(...raw) - 1;
  const hi = Math.max(...raw) + 1;
  const x = (v: number) => pad.l + ((v - t0) / (t1 - t0)) * (W - pad.l - pad.r);
  const y = (db: number) => pad.t + ((hi - db) / (hi - lo)) * (H - pad.t - pad.b);
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 10, maxWidth: 820 }}>
      {/* Legend is plain HTML so it stays readable on phones, where the chart shrinks. */}
      <div aria-hidden="true" style={{ display: 'flex', flexWrap: 'wrap', gap: '8px 24px', fontSize: 16, fontWeight: 700 }}>
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
          <span style={{ width: 10, height: 10, borderRadius: '50%', background: 'rgba(201,214,238,0.7)' }} />
          Raw mic readings (jumpy)
        </span>
        <span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}>
          <span style={{ width: 26, height: 5, borderRadius: 3, background: GOLD }} />
          Kalman filter (smooth)
        </span>
      </div>
    <svg viewBox={`0 0 ${W} ${H}`} role="img" aria-label="Grey dots jump up and down. The gold Kalman line runs smoothly through the middle of them." style={svgStyle}>
      {raw.map((v, i) => (
        <circle key={i} cx={x(t[i])} cy={y(v)} r="2.4" fill="rgba(201,214,238,0.45)" />
      ))}
      <polyline points={smooth.map((v, i) => `${x(t[i]).toFixed(1)},${y(v).toFixed(1)}`).join(' ')} fill="none" stroke={GOLD} strokeWidth="4" strokeLinecap="round" />
    </svg>
    </div>
  );
}

/** MATLAB to website in four boxes. */
export function DataFlowDiagram() {
  const steps: { title: string; file: string; text: string; accent: string }[] = [
    { title: 'Sensor log', file: 'server/data/lumen.db', text: 'One row per floor per minute', accent: BLUE },
    { title: 'MATLAB', file: 'run_lumen_peak_hours.m', text: 'Does the math', accent: GOLD },
    { title: 'JSON file', file: 'web/src/data/peakHours.json', text: 'Saves the answers', accent: GREEN },
    { title: 'Website', file: 'PeakHoursCharts.tsx', text: 'Draws the charts', accent: LAVENDER },
  ];
  return (
    <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'stretch', gap: 8 }}>
      {steps.map((s, i) => (
        <div key={s.title} style={{ display: 'contents' }}>
          <div
            style={{
              flex: '1 1 150px',
              minWidth: 0,
              display: 'flex',
              flexDirection: 'column',
              gap: 6,
              padding: 16,
              background: '#122851',
              borderRadius: 14,
              borderTop: `4px solid ${s.accent}`,
            }}
          >
            <b style={{ fontSize: 18 }}>{s.title}</b>
            <span style={{ fontSize: 15, color: '#FFFFFF' }}>{s.text}</span>
            <code style={{ fontFamily: MONO, fontSize: 11, color: MUTED, overflowWrap: 'anywhere' }}>{s.file}</code>
          </div>
          {i < steps.length - 1 && (
            <span aria-hidden="true" style={{ alignSelf: 'center', fontSize: 28, fontWeight: 900, color: BLUE }}>
              →
            </span>
          )}
        </div>
      ))}
    </div>
  );
}
