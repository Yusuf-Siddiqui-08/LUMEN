import { createContext, type CSSProperties, Fragment, type ReactNode, useContext } from 'react';
import { BLUE, GOLD, MONO, MUTED } from '../lib/logic';
import { type CitationRegistry, createCitationRegistry, REFERENCES, type RefKey } from '../lib/references';

/**
 * IEEE-style numbered citations.
 *
 *   <CitationScope>
 *     ... text <Cite k="S8" /> ... more text <Cite k={['S1', 'S2']} /> ...
 *     <References />
 *   </CitationScope>
 *
 * Numbers are assigned in render order, which is document order, so the first key cited
 * on a page is [1]. Each scope starts again at 1. <References /> must come after every
 * <Cite /> in the scope.
 */

const CitationContext = createContext<CitationRegistry | null>(null);

export function CitationScope({ children }: { children: ReactNode }) {
  // A fresh registry on every render keeps the numbers in document order.
  const registry = createCitationRegistry();
  return <CitationContext.Provider value={registry}>{children}</CitationContext.Provider>;
}

function useRegistry(): CitationRegistry {
  const registry = useContext(CitationContext);
  if (!registry) throw new Error('<Cite> and <References> must be inside a <CitationScope>');
  return registry;
}

/*
 * Inline citation links are exempt from the 44 px touch-target rule because they sit
 * inside a sentence ([S33] W3C, "Understanding SC 2.5.5: Target size (Level AAA)").
 * They stay keyboard-focusable and get the site's gold focus ring from styles.css.
 */
const citeLink: CSSProperties = {
  color: BLUE,
  fontSize: '0.8em',
  fontWeight: 700,
  textDecoration: 'none',
  whiteSpace: 'nowrap',
  fontVariantNumeric: 'tabular-nums',
};

/** Inline marker(s) like [3] or [1], [2], linking to the page's reference list. */
export function Cite({ k }: { k: RefKey | readonly RefKey[] }) {
  const registry = useRegistry();
  const keys = typeof k === 'string' ? [k] : k;
  const nums = keys.map((key) => registry.number(key));
  return (
    <span className="cite" data-cite={keys.join(' ')}>
      {' '}
      {nums.map((n, i) => (
        <Fragment key={n}>
          {i > 0 && ', '}
          <a href={`#ref-${n}`} aria-label={`Reference ${n}`} style={citeLink}>
            [{n}]
          </a>
        </Fragment>
      ))}
    </span>
  );
}

/** Splits an IEEE entry so its URL becomes a link that opens in a new tab. */
function ReferenceText({ text, url }: { text: string; url?: string }) {
  const at = url ? text.indexOf(url) : -1;
  if (!url || at < 0) return <>{text}</>;
  return (
    <>
      {text.slice(0, at)}
      <a href={url} target="_blank" rel="noopener noreferrer" style={{ color: BLUE, overflowWrap: 'anywhere' }}>
        {url}
      </a>
      {text.slice(at + url.length)}
    </>
  );
}

/** The page's numbered reference list, styled like the other page sections. */
export function References({ style }: { style?: CSSProperties }) {
  const keys = useRegistry().keys();
  if (keys.length === 0) return null;
  return (
    <section id="references" aria-labelledby="references-h" style={{ paddingTop: 80, display: 'flex', flexDirection: 'column', gap: 18, ...style }}>
      <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
        <span style={{ fontFamily: MONO, fontSize: 13, letterSpacing: '0.14em', color: GOLD }}>SOURCES</span>
        <h2 id="references-h" style={{ margin: 0, fontSize: 'clamp(1.75rem, 3vw, 2.25rem)', fontWeight: 900, lineHeight: 1.1 }}>
          References
        </h2>
      </div>
      <ol
        style={{
          margin: 0,
          padding: '18px 20px',
          listStyle: 'none',
          display: 'flex',
          flexDirection: 'column',
          gap: 10,
          background: '#0A2150',
          border: '1px solid rgba(117,173,234,0.22)',
          borderRadius: 14,
        }}
      >
        {keys.map((key, i) => {
          const ref = REFERENCES[key];
          return (
            <li
              key={key}
              id={`ref-${i + 1}`}
              data-ref-key={key}
              style={{ display: 'flex', gap: 10, fontSize: 14, lineHeight: 1.55, color: MUTED, scrollMarginTop: 16, minWidth: 0 }}
            >
              <span style={{ flex: 'none', minWidth: '2.4em', fontFamily: MONO, color: '#FFFFFF', fontVariantNumeric: 'tabular-nums' }}>[{i + 1}]</span>
              <span style={{ minWidth: 0, overflowWrap: 'anywhere' }}>
                <ReferenceText text={ref.text} url={'url' in ref ? ref.url : undefined} />
              </span>
            </li>
          );
        })}
      </ol>
    </section>
  );
}
