import { QUIET_MAX_DB, SOCIAL_MIN_DB } from './noiseBands';
import type { FloorsPayload, Vibe } from './types';

/* ---------- Design tokens ---------- */
export const GREEN = '#3DDB96';
export const GOLD = '#F4B601';
export const RED = '#F25E5E';
export const RED_TEXT = '#FF7A72';
export const BLUE = '#75ADEA';
export const LAVENDER = '#C3B1FF';
export const INK = '#0B1B3A';
export const EMPTY = '#334C81';
export const MUTED = '#C9D6EE';
export const MUTED_2 = '#9FB3DA';
/** Greyed-out look for floors whose sensors stopped reporting. */
export const STALE = { bg: '#1C2A47', border: '#6B7BA0', text: '#B4C0D9', seg: '#5B6A8C' };

export const MONO = "'JetBrains Mono', ui-monospace, Menlo, monospace";

export const ZONE_NAMES = ['Quiet Study', 'Group Tables', 'Lounge Area', 'Computer Area'];
/**
 * Floor map tile colours. The green and blue are a shade darker than the prototype
 * (#2D8862, #3E7ABC) so small white text on them passes 4.5:1.
 */
export const ZONE_TILE = ['#2B805C', '#C74E4C', '#6B4DA2', '#3B75B5'];
/** Floor map grid order: Quiet Study, Group Tables / Computer Area, Lounge Area. */
export const MAP_ORDER = [0, 1, 3, 2];
export const VIBE_PILL: Record<Vibe, string> = { Quiet: GREEN, Collab: BLUE, Social: GOLD, 'Group rooms': LAVENDER };

export type Need = 'All' | Vibe;
export const NEEDS: { id: Need; label: string }[] = [
  { id: 'All', label: 'All floors' },
  { id: 'Quiet', label: 'Quiet' },
  { id: 'Collab', label: 'Collab' },
  { id: 'Social', label: 'Social' },
  { id: 'Group rooms', label: 'Group rooms' },
];
export const ASK: Record<Need, string> = {
  All: 'Best bet right now:',
  Quiet: 'Want quiet?',
  Collab: 'Want to collab?',
  Social: 'Want to hang out?',
  'Group rooms': 'Need a group room?',
};

/* ---------- Design parameters (team decisions, no outside source) ---------- */
/* Each one is listed in the "Design parameters" table in the root README.md. */

/** Free seats that count as "plenty of room" for the recommendation. Design choice. Validated by watching recommendations at the 11:00 to 14:00 peak. */
export const PLENTY_OF_ROOM_SEATS = 15;
/** Under this many free seats a floor is "Filling up" and its seats turn gold. Design choice. Validated by watching recommendations at the 11:00 to 14:00 peak. */
export const FILLING_UP_SEATS = 10;
/** Zone % full at which a zone reads "Moderate". Design choice. Validated by the one-hour headcount comparison at the 11:00 to 14:00 peak. */
export const ZONE_MODERATE_PCT = 50;
/** Zone % full at which a zone reads "Busy". Design choice. Validated by the one-hour headcount comparison at the 11:00 to 14:00 peak. */
export const ZONE_BUSY_PCT = 75;
/** Zone % full at which a zone reads "Full". Design choice. Validated by the one-hour headcount comparison at the 11:00 to 14:00 peak. */
export const ZONE_FULL_PCT = 100;
/** Noise meter: dB where the bars start, lit = round((dB - 30) / 4). Design choice. Validated by the noise meter tests in web/test/logic.test.ts (display only). */
export const NOISE_METER_BASE_DB = 30;
/** Noise meter: dB per lit bar. Design choice. Validated by the noise meter tests in web/test/logic.test.ts (display only). */
export const NOISE_METER_DB_PER_BAR = 4;
/** Noise meter: number of bars; at least 1 is always lit. Design choice. Validated by the noise meter tests in web/test/logic.test.ts (display only). */
export const NOISE_METER_BARS = 10;

/* ---------- The floor model every screen uses ---------- */
export interface Zone {
  name: string;
  pct: number;
}

export interface Floor {
  n: number;
  vibe: Vibe;
  cap: number;
  free: number;
  onFloor: number;
  db: number | null;
  zones: Zone[];
  stale: boolean;
  /** Seconds since the floor last reported, or null if it never has. */
  ageS: number | null;
}

/**
 * Turn the API payload into floors, re-checking staleness against the local clock.
 * clockOffsetMs = server time minus local time, so a kiosk with a wrong clock still
 * greys out floors correctly. If the server itself is unreachable the ages keep growing.
 */
export function toFloors(p: FloorsPayload, nowMs: number, clockOffsetMs = 0): Floor[] {
  const serverNow = nowMs + clockOffsetMs;
  return p.floors.map((f) => {
    const ageS = f.updated_at ? Math.max(0, (serverNow - Date.parse(f.updated_at)) / 1000) : null;
    const stale = f.stale || ageS === null || ageS > p.stale_after_s;
    return {
      n: f.floor,
      vibe: f.vibe,
      cap: f.capacity,
      free: f.seats_free,
      onFloor: f.on_floor,
      db: f.noise_db,
      zones: f.zones.map((z) => ({ name: z.name, pct: z.pct })),
      stale,
      ageS,
    };
  });
}

export function seatColor(free: number): string {
  return free === 0 ? RED : free < FILLING_UP_SEATS ? GOLD : GREEN;
}

export function zoneStatus(p: number): [string, string] {
  if (p >= ZONE_FULL_PCT) return ['Full', RED];
  if (p >= ZONE_BUSY_PCT) return ['Busy', RED];
  if (p >= ZONE_MODERATE_PCT) return ['Moderate', GOLD];
  return ['Available', GREEN];
}

export function stairsMin(n: number): number {
  return n <= 3 ? 1 : n <= 5 ? 2 : 3;
}

/** "3:40", the clock style on every LUMEN screen. */
export function fmtClock(t: number): string {
  const d = new Date(t);
  const h = d.getHours() % 12 || 12;
  return `${h}:${String(d.getMinutes()).padStart(2, '0')}`;
}

export function statusWord(f: Floor): string {
  if (f.stale) return lastUpdatedText(f.ageS);
  if (f.free === 0) return 'Full, skip this floor';
  return f.free < FILLING_UP_SEATS ? 'Filling up' : 'Plenty of room';
}

/** "Last updated 3 min ago", required whenever a floor's data is stale. */
export function lastUpdatedText(ageS: number | null): string {
  if (ageS === null) return 'No data yet';
  const min = Math.max(1, Math.floor(ageS / 60));
  if (min >= 120) return `Last updated ${Math.floor(min / 60)} h ago`;
  return `Last updated ${min} min ago`;
}

/**
 * Noise word for a reading, on the same bands as the charts and the Kalman test:
 * under 45 dB "Library quiet", 45 to 60 dB "Low chatter", over 60 dB "Social".
 * There is no fourth "Loud" tier: it would need a third threshold with no source.
 */
export function dbWord(db: number): string {
  if (db < QUIET_MAX_DB) return 'Library quiet';
  if (db <= SOCIAL_MIN_DB) return 'Low chatter';
  return 'Social';
}

/** Ten-bar noise meter: how many bars are lit and in what colour (green under 45, gold 45 to 60, red over 60). */
export function noiseMeter(db: number): { lit: number; color: string } {
  return {
    lit: Math.max(1, Math.min(NOISE_METER_BARS, Math.round((db - NOISE_METER_BASE_DB) / NOISE_METER_DB_PER_BAR))),
    color: db < QUIET_MAX_DB ? GREEN : db <= SOCIAL_MIN_DB ? GOLD : RED,
  };
}

/** How many of the 14 occupancy segments are lit. */
export function litSegments(f: Pick<Floor, 'cap' | 'free'>, total = 14): number {
  return Math.round(((f.cap - f.free) / f.cap) * total);
}

export function occupancyPct(f: Pick<Floor, 'cap' | 'free'>): number {
  return Math.round(((f.cap - f.free) / f.cap) * 100);
}

/** The zone with the most room (lowest % full, under 100). -1 if every zone is full. */
export function bestZoneIndex(zones: Zone[]): number {
  let best = -1;
  let bestPct = 101;
  zones.forEach((z, k) => {
    if (z.pct < ZONE_FULL_PCT && z.pct < bestPct) {
      bestPct = z.pct;
      best = k;
    }
  });
  return best;
}

/** Map tiles in prototype order, falling back to list order for other zone sets. */
export function mapOrder(zones: Zone[]): number[] {
  return zones.length === 4 ? MAP_ORDER : zones.map((_, i) => i);
}

/**
 * The recommendation rule from the prototype: the closest floor (lowest number, nearest
 * the lobby) with at least PLENTY_OF_ROOM_SEATS (15) free seats; otherwise the matching
 * floor with the most free seats (ties go to the closer floor). Floors with stale data are
 * never recommended. Taking the first floor that is good enough, not searching for the best,
 * is satisficing. [S17] H. A. Simon, "A behavioral model of rational choice," 1955.
 * The 15-seat bar itself is a design choice.
 */
export function pickFor(need: Need, floors: Floor[]): Floor | null {
  const live = floors.filter((f) => !f.stale);
  const match = need === 'All' ? live : live.filter((f) => f.vibe === need);
  const open = match.filter((f) => f.free > 0);
  const plenty = open.filter((f) => f.free >= PLENTY_OF_ROOM_SEATS).sort((a, b) => a.n - b.n);
  if (plenty.length) return plenty[0];
  return open.slice().sort((a, b) => b.free - a.free || a.n - b.n)[0] ?? null;
}

export interface Recommendation {
  title: string;
  sub: string;
  floor: Floor | null;
}

export function seatsFreeText(free: number): string {
  return `${free} seat${free === 1 ? '' : 's'} free`;
}

export function recommend(need: Need, floors: Floor[]): Recommendation {
  const pick = pickFor(need, floors);
  if (pick) {
    return {
      title: `${ASK[need]} Floor ${pick.n}.`,
      sub: `${seatsFreeText(pick.free)}. ${pick.free >= PLENTY_OF_ROOM_SEATS ? 'Closest floor with plenty of room.' : 'Most open seats for that vibe.'}`,
      floor: pick,
    };
  }
  const matching = need === 'All' ? floors : floors.filter((f) => f.vibe === need);
  const what = need === 'All' ? 'floor' : `${need.toLowerCase()} floor`;
  if (matching.length > 0 && matching.every((f) => f.stale)) {
    return { title: `No live count for any ${what} right now.`, sub: 'The sensors are not reporting. Try again in a few minutes.', floor: null };
  }
  return { title: `Every ${what} is full.`, sub: 'Try another vibe for now.', floor: null };
}

export function ordinal(n: number): string {
  const s = ['th', 'st', 'nd', 'rd'];
  const v = n % 100;
  return n + (s[(v - 20) % 10] || s[v] || s[0]);
}
