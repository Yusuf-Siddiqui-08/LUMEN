/**
 * Every source the LUMEN site cites, in IEEE format, keyed S1, S2, ... as in the
 * project's master reference list. Pages cite by key with <Cite k="S8" /> and list
 * them with <References />; the numbers [1], [2], ... are worked out per page in
 * order of first citation (see createCitationRegistry), never typed by hand.
 *
 * `text` is the exact IEEE entry. `url`, when present, appears inside `text` and is
 * rendered as a link.
 */

export interface Reference {
  text: string;
  url?: string;
}

export const REFERENCES = {
  S1: {
    text: 'Acoustics: Description, Measurement and Assessment of Environmental Noise, Part 1: Basic Quantities and Assessment Procedures, ISO Standard 1996-1:2016, Mar. 2016. [Online]. Available: https://www.iso.org/standard/59765.html',
    url: 'https://www.iso.org/standard/59765.html',
  },
  S2: {
    text: 'Government of Ontario, "Appendix B: Determining noise exposure and calculating Lex,8," in A Guide to the Noise Regulation under the Occupational Health and Safety Act. [Online]. Available: https://www.ontario.ca/document/guide-noise-regulation-under-occupational-health-and-safety-act/appendix-b-determining-noise-exposure-and-calculating-lex8. Accessed: Dec. 1, 2026.',
    url: 'https://www.ontario.ca/document/guide-noise-regulation-under-occupational-health-and-safety-act/appendix-b-determining-noise-exposure-and-calculating-lex8',
  },
  S3: {
    text: 'U.S. Federal Highway Administration, "Chapter 2: Noise measurements," in Highway Construction Noise: Measurement, Prediction, and Mitigation (Special Report). Washington, DC, USA: U.S. Dept. of Transportation, updated Jun. 28, 2017. [Online]. Available: https://www.fhwa.dot.gov/ENVIRonment/noise/construction_noise/special_report/hcn02.cfm. Accessed: Dec. 1, 2026.',
    url: 'https://www.fhwa.dot.gov/ENVIRonment/noise/construction_noise/special_report/hcn02.cfm',
  },
  S4: {
    text: 'B. Truax, Ed., "Equivalent energy level," in Handbook for Acoustic Ecology, 2nd ed. Cambridge Street Publishing, 1999. [Online]. Available: https://www.sfu.ca/sonic-studio-webdav/cmns/Handbook5/handbook/Equivalent_Energy_Level.html. Accessed: Dec. 1, 2026.',
    url: 'https://www.sfu.ca/sonic-studio-webdav/cmns/Handbook5/handbook/Equivalent_Energy_Level.html',
  },
  S5: {
    text: 'Electroacoustics: Sound Level Meters, Part 1: Specifications, IEC Standard 61672-1:2013, Sep. 2013. [Online]. Available: https://webstore.iec.ch/publication/5708',
    url: 'https://webstore.iec.ch/publication/5708',
  },
  S6: {
    text: 'R. E. Kalman, "A new approach to linear filtering and prediction problems," Trans. ASME, J. Basic Eng., vol. 82, no. 1, pp. 35–45, Mar. 1960, doi: 10.1115/1.3662552.',
  },
  S7: {
    text: 'G. Welch and G. Bishop, "An introduction to the Kalman filter," Dept. Comput. Sci., Univ. North Carolina at Chapel Hill, Chapel Hill, NC, USA, Tech. Rep. TR 95-041, updated Jul. 24, 2006. [Online]. Available: https://www.cs.unc.edu/~welch/kalman/kalmanIntro.html',
    url: 'https://www.cs.unc.edu/~welch/kalman/kalmanIntro.html',
  },
  S8: {
    text: 'Point Six Wireless, LLC, "Pulsed wireless directional object counter," U.S. Patent 7 448 548 B1. [Online]. Available: https://patents.google.com/patent/US7448548',
    url: 'https://patents.google.com/patent/US7448548',
  },
  S9: {
    text: 'J. G. Ganssle, "A guide to debouncing," The Ganssle Group, Baltimore, MD, USA, Rev. 3, Jun. 2008. [Online]. Available: https://www.ganssle.com/debouncing.htm',
    url: 'https://www.ganssle.com/debouncing.htm',
  },
  S10: {
    text: 'J. Lewis, "Understanding microphone sensitivity," Analog Dialogue, vol. 46, no. 2, May 2012. [Online]. Available: https://www.analog.com/en/resources/analog-dialogue/articles/understanding-microphone-sensitivity.html',
    url: 'https://www.analog.com/en/resources/analog-dialogue/articles/understanding-microphone-sensitivity.html',
  },
  S11: {
    text: 'InvenSense, "INMP441 omnidirectional microphone with bottom port and I²S digital output," Datasheet DS-INMP441-00, Rev. 1.1, May 2014. [Online]. Available: https://invensense.tdk.com/digital/inmp441',
    url: 'https://invensense.tdk.com/digital/inmp441',
  },
  S12: {
    text: 'InfluxData, "Work with Prometheus counters," Flux documentation. [Online]. Available: https://docs.influxdata.com/flux/v0/prometheus/metric-types/counter/. Accessed: Dec. 1, 2026.',
    url: 'https://docs.influxdata.com/flux/v0/prometheus/metric-types/counter/',
  },
  S13: {
    text: 'R. Elz and R. Bush, "Serial number arithmetic," RFC 1982, Aug. 1996, doi: 10.17487/RFC1982.',
  },
  S14: {
    text: 'S. Kent, "IP Encapsulating Security Payload (ESP)," RFC 4303, Dec. 2005, doi: 10.17487/RFC4303.',
  },
  S15: {
    text: 'NIST/SEMATECH, "1.3.5.1 Measures of location," in e-Handbook of Statistical Methods. [Online]. Available: https://itl.nist.gov/div898/handbook/eda/section3/eda351.htm. Accessed: Dec. 1, 2026.',
    url: 'https://itl.nist.gov/div898/handbook/eda/section3/eda351.htm',
  },
  S16: {
    text: 'A. Banks, E. Briggs, K. Borgendale, and R. Gupta, Eds., "MQTT Version 5.0," OASIS Standard, Mar. 7, 2019. [Online]. Available: https://docs.oasis-open.org/mqtt/mqtt/v5.0/mqtt-v5.0.html',
    url: 'https://docs.oasis-open.org/mqtt/mqtt/v5.0/mqtt-v5.0.html',
  },
  S17: {
    text: 'H. A. Simon, "A behavioral model of rational choice," Q. J. Econ., vol. 69, no. 1, pp. 99–118, 1955.',
  },
  S18: {
    text: 'Centers for Disease Control and Prevention, "Public health and scientific information," Noise-Induced Hearing Loss. [Online]. Available: https://www.cdc.gov/nceh/hearing_loss/public_health_scientific_info.html. Accessed: Dec. 1, 2026.',
    url: 'https://www.cdc.gov/nceh/hearing_loss/public_health_scientific_info.html',
  },
  S19: {
    text: 'National Institute for Occupational Safety and Health, "Noise levels by decibels," CDC Stacks. [Online]. Available: https://stacks.cdc.gov/view/cdc/78630. Accessed: Dec. 1, 2026.',
    url: 'https://stacks.cdc.gov/view/cdc/78630',
  },
  S20: {
    text: 'The MathWorks, Inc., "movmean: Moving mean," MATLAB documentation. [Online]. Available: https://www.mathworks.com/help/matlab/ref/movmean.html. Accessed: Dec. 1, 2026.',
    url: 'https://www.mathworks.com/help/matlab/ref/movmean.html',
  },
  S21: {
    text: 'NIST/SEMATECH, "4.4.3.1 Least squares," in e-Handbook of Statistical Methods. [Online]. Available: https://itl.nist.gov/div898/handbook/pmd/section4/pmd431.htm. Accessed: Dec. 1, 2026.',
    url: 'https://itl.nist.gov/div898/handbook/pmd/section4/pmd431.htm',
  },
  S22: {
    text: 'Encyclopaedia Britannica, "Pearson\'s correlation coefficient." [Online]. Available: https://www.britannica.com/topic/Pearsons-correlation-coefficient. Accessed: Dec. 1, 2026.',
    url: 'https://www.britannica.com/topic/Pearsons-correlation-coefficient',
  },
  S23: {
    text: 'G. E. P. Box and M. E. Muller, "A note on the generation of random normal deviates," Ann. Math. Statist., vol. 29, no. 2, pp. 610–611, Jun. 1958, doi: 10.1214/aoms/1177706645.',
  },
  S24: {
    text: 'L. Noll, K. Vo, D. Eastlake 3rd, and T. Hansen, "The FNV non-cryptographic hash algorithm," RFC 9923, Feb. 2026, doi: 10.17487/RFC9923.',
  },
  S25: {
    text: 'Espressif Systems, "ESP32-WROOM-32 datasheet." [Online]. Available: https://www.espressif.com/sites/default/files/documentation/esp32-wroom-32_datasheet_en.pdf. Accessed: Dec. 1, 2026.',
    url: 'https://www.espressif.com/sites/default/files/documentation/esp32-wroom-32_datasheet_en.pdf',
  },
  S26: {
    text: 'SparkFun Electronics, "Voltage dividers." [Online]. Available: https://learn.sparkfun.com/tutorials/voltage-dividers. Accessed: Dec. 1, 2026.',
    url: 'https://learn.sparkfun.com/tutorials/voltage-dividers',
  },
  S27: {
    text: 'ON Semiconductor, "P2N2222A amplifier transistors NPN silicon," Datasheet P2N2222A/D. [Online]. Available: https://www.onsemi.com/pdf/datasheet/p2n2222a-d.pdf. Accessed: Dec. 1, 2026.',
    url: 'https://www.onsemi.com/pdf/datasheet/p2n2222a-d.pdf',
  },
  S28: {
    text: 'The Ohio State University, High Energy Density Physics, "Laser classification." [Online]. Available: https://hedp.osu.edu/classes/laser-training/classification. Accessed: Dec. 1, 2026.',
    url: 'https://hedp.osu.edu/classes/laser-training/classification',
  },
  S29: {
    text: 'Silicon Labs, "Bluetooth advertising data basics," Bluetooth documentation. [Online]. Available: https://docs.silabs.com/bluetooth/5.0/bluetooth-fundamentals-advertising-scanning. Accessed: Dec. 1, 2026.',
    url: 'https://docs.silabs.com/bluetooth/5.0/bluetooth-fundamentals-advertising-scanning',
  },
  S30: {
    text: 'WHATWG, "9.2 Server-sent events," in HTML Living Standard. [Online]. Available: https://html.spec.whatwg.org/multipage/server-sent-events.html. Accessed: Dec. 1, 2026.',
    url: 'https://html.spec.whatwg.org/multipage/server-sent-events.html',
  },
  S31: {
    text: 'SQLite, "The ON CONFLICT clause." [Online]. Available: https://sqlite.org/lang_conflict.html. Accessed: Dec. 1, 2026.',
    url: 'https://sqlite.org/lang_conflict.html',
  },
  S32: {
    text: 'Seagull Scientific, "Error correction (QR Code)," BarTender help. [Online]. Available: https://help.seagullscientific.com/10.1/en/Content/ErrorCorrection_QRCode.html. Accessed: Dec. 1, 2026. (Levels are defined in ISO/IEC 18004:2015, Information technology: Automatic identification and data capture techniques: QR Code bar code symbology specification.)',
    url: 'https://help.seagullscientific.com/10.1/en/Content/ErrorCorrection_QRCode.html',
  },
  S33: {
    text: 'W3C, "Understanding SC 2.5.5: Target size (Level AAA)," in Understanding WCAG 2.1. [Online]. Available: https://www.w3.org/WAI/WCAG21/Understanding/target-size.html. Accessed: Dec. 1, 2026.',
    url: 'https://www.w3.org/WAI/WCAG21/Understanding/target-size.html',
  },
  S34: {
    text: 'Web Platform Incubator Community Group, "User-Agent Client Hints," Draft Community Group Report. [Online]. Available: https://wicg.github.io/ua-client-hints. Accessed: Dec. 1, 2026.',
    url: 'https://wicg.github.io/ua-client-hints',
  },
  S35: {
    text: 'MDN Web Docs, "pointer CSS media feature" (Media Queries Level 4). [Online]. Available: https://developer.mozilla.org/en-US/docs/Web/CSS/@media/pointer. Accessed: Dec. 1, 2026.',
    url: 'https://developer.mozilla.org/en-US/docs/Web/CSS/@media/pointer',
  },
  S36: {
    text: 'A. Cavoukian, "Privacy by Design: The 7 foundational principles," Information and Privacy Commissioner of Ontario, Toronto, ON, Canada. [Online]. Available: https://www.ietf.org/slides/slides-privacyws-privacy-by-design-the-seven-foundational-principles-00.pdf. Accessed: Dec. 1, 2026.',
    url: 'https://www.ietf.org/slides/slides-privacyws-privacy-by-design-the-seven-foundational-principles-00.pdf',
  },
  S37: {
    text: 'The MathWorks, Inc., "fillmissing: Fill missing entries," MATLAB documentation. [Online]. Available: https://www.mathworks.com/help/matlab/ref/fillmissing.html. Accessed: Dec. 1, 2026.',
    url: 'https://www.mathworks.com/help/matlab/ref/fillmissing.html',
  },
} as const satisfies Record<string, Reference>;

export type RefKey = keyof typeof REFERENCES;

export function isRefKey(key: string): key is RefKey {
  return Object.prototype.hasOwnProperty.call(REFERENCES, key);
}

/**
 * Per-page numbering. The first key cited gets 1, the next new key 2, and so on;
 * citing a key again reuses its number. So a page's numbers always run 1..n with no gaps.
 */
export interface CitationRegistry {
  /** The number for this key on this page, assigning the next one if it is new. */
  number(key: RefKey): number;
  /** Keys in the order they were first cited. */
  keys(): RefKey[];
}

export function createCitationRegistry(): CitationRegistry {
  const order: RefKey[] = [];
  const index = new Map<RefKey, number>();
  return {
    number(key) {
      if (!isRefKey(key)) throw new Error(`Unknown reference key: ${String(key)}`);
      let n = index.get(key);
      if (n === undefined) {
        order.push(key);
        n = order.length;
        index.set(key, n);
      }
      return n;
    },
    keys: () => [...order],
  };
}
