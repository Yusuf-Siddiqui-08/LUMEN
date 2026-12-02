/**
 * The noise bands every LUMEN screen, chart and test uses:
 *   Quiet         under QUIET_MAX_DB
 *   Low chatter   QUIET_MAX_DB to SOCIAL_MIN_DB (both ends included)
 *   Social        over SOCIAL_MIN_DB
 * logic.ts (dbWord, noiseMeter), kalman.ts (noiseBand) and PeakHoursCharts.tsx all
 * read these two numbers, so the bands cannot drift apart again. The MATLAB
 * noiseBand in matlab/run_lumen_peak_hours.m uses the same edges:
 * b = (db >= 45) + (db > 60).
 */

/**
 * Upper edge of "Quiet". 45 dB is the indoor level EPA identified for conversation,
 * sleep and work. [S18] Centers for Disease Control and Prevention, "Public health
 * and scientific information," Noise-Induced Hearing Loss.
 */
export const QUIET_MAX_DB = 45;

/**
 * Lower edge of "Social". Normal conversation is about 60 dB. [S19] National Institute
 * for Occupational Safety and Health, "Noise levels by decibels," CDC Stacks.
 */
export const SOCIAL_MIN_DB = 60;
