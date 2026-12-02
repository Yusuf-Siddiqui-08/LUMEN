import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { ComponentType } from 'react';
import { renderToStaticMarkup } from 'react-dom/server';
import { MemoryRouter } from 'react-router-dom';
import { describe, expect, it } from 'vitest';
import { FloorsProvider } from '../src/lib/floors';
import { createCitationRegistry, isRefKey, REFERENCES } from '../src/lib/references';
import DataMath from '../src/pages/data/DataMath';
import Hardware from '../src/pages/hardware/Hardware';
import Home from '../src/pages/Home';

const src = (rel: string) => readFileSync(fileURLToPath(new URL(`../src/${rel}`, import.meta.url)), 'utf8');

/** Pages with a References list: [route, component, source files that hold its citations]. */
const PAGES: [string, ComponentType, string[]][] = [
  ['/hardware', Hardware, ['pages/hardware/Hardware.tsx', 'pages/hardware/HardwareContent.tsx']],
  ['/data', DataMath, ['pages/data/DataMath.tsx']],
  ['/', Home, ['pages/Home.tsx']],
];

function render(route: string, Page: ComponentType): string {
  return renderToStaticMarkup(
    <MemoryRouter initialEntries={[route]}>
      <FloorsProvider>
        <Page />
      </FloorsProvider>
    </MemoryRouter>,
  );
}

describe('citation registry', () => {
  it('numbers keys in order of first citation and reuses numbers', () => {
    const r = createCitationRegistry();
    expect(r.number('S8')).toBe(1);
    expect(r.number('S1')).toBe(2);
    expect(r.number('S8')).toBe(1);
    expect(r.number('S30')).toBe(3);
    expect(r.keys()).toEqual(['S8', 'S1', 'S30']);
  });

  it('rejects unknown keys', () => {
    // @ts-expect-error not a key in references.ts
    expect(() => createCitationRegistry().number('S99')).toThrow();
  });

  it('has an IEEE entry for every key, with its URL inside the text', () => {
    for (const [key, ref] of Object.entries(REFERENCES)) {
      expect(key).toMatch(/^S\d+$/);
      expect(ref.text.length).toBeGreaterThan(20);
      if ('url' in ref) expect(ref.text).toContain(ref.url);
    }
  });
});

describe.each(PAGES)('citations on %s', (route, Page, files) => {
  const html = render(route, Page);
  const cites = [...html.matchAll(/<span class="cite" data-cite="([^"]+)">(.*?)<\/span>/g)].map((m) => ({
    keys: m[1].split(' '),
    nums: [...m[2].matchAll(/href="#ref-(\d+)"/g)].map((x) => Number(x[1])),
  }));
  const entries = [...html.matchAll(/<li id="ref-(\d+)" data-ref-key="([^"]+)"/g)].map((m) => ({ n: Number(m[1]), key: m[2] }));

  it('every key used in the source exists in references.ts', () => {
    const used = files.flatMap((f) => [...src(f).matchAll(/<Cite k=\{?\[?([^/>]+?)\]?\}? \/>/g)].flatMap((m) => [...m[1].matchAll(/S\d+/g)].map((x) => x[0])));
    expect(used.length).toBeGreaterThan(0);
    for (const key of used) expect(isRefKey(key), key).toBe(true);
  });

  it('has a References section whose numbers run 1..n with no gaps', () => {
    expect(html).toContain('id="references"');
    expect(entries.length).toBeGreaterThan(0);
    expect(entries.map((e) => e.n)).toEqual(entries.map((_, i) => i + 1));
    expect(new Set(entries.map((e) => e.key)).size).toBe(entries.length);
    for (const e of entries) expect(isRefKey(e.key), e.key).toBe(true);
  });

  it('numbers references in order of first citation, and every [n] points at the right entry', () => {
    const firstSeen: number[] = [];
    for (const c of cites) {
      expect(c.nums).toHaveLength(c.keys.length);
      c.keys.forEach((key, i) => {
        const n = c.nums[i];
        expect(entries[n - 1]?.key, `[${n}] should be ${key}`).toBe(key);
        if (!firstSeen.includes(n)) firstSeen.push(n);
      });
    }
    expect(firstSeen).toEqual(entries.map((e) => e.n));
  });

  it('opens reference URLs in a new tab safely', () => {
    const list = html.slice(html.indexOf('id="references"'));
    const links = [...list.matchAll(/<a href="https?:[^"]+"([^>]*)>/g)];
    expect(links.length).toBeGreaterThan(0);
    for (const l of links) {
      expect(l[1]).toContain('target="_blank"');
      expect(l[1]).toContain('rel="noopener noreferrer"');
    }
  });
});

describe('kiosk screens', () => {
  it.each(['pages/Lobby.tsx', 'pages/FloorScreen.tsx'])('%s has no clickable citations or reference list', (file) => {
    expect(src(file)).not.toMatch(/<Cite|<References|components\/Citations/);
  });
});
