/** Attendance calculations shared by the app. Keep this TypeScript module as the app import target. */
export function attendancePercent(attended: number, held: number): number {
  if (held <= 0) return 0;
  return Math.round((attended / held) * 100);
}

export function futureAbsencesAllowed(attended: number, held: number, futureSessions: number, thresholdPercent: number): number {
  if (futureSessions <= 0) return 0;
  const threshold = Math.min(100, Math.max(0, thresholdPercent)) / 100;
  return Math.max(0, Math.floor(attended + futureSessions - threshold * (held + futureSessions) + 1e-9));
}

export function canMeetThreshold(attended: number, held: number, futureSessions: number, thresholdPercent: number): boolean {
  const threshold = Math.min(100, Math.max(0, thresholdPercent)) / 100;
  if (futureSessions <= 0) return held > 0 && attended / held >= threshold;
  return attended + futureSessions + 1e-9 >= threshold * (held + futureSessions);
}

/** Maximum additional consecutive absences while remaining at or above the threshold. */
export function currentAbsencesAllowed(attended: number, held: number, thresholdPercent: number): number {
  const threshold = Math.min(100, Math.max(0, thresholdPercent)) / 100;
  if (held <= 0 || attended / held < threshold) return 0;
  if (threshold === 0) return Infinity;
  return Math.max(0, Math.floor(attended / threshold - held + 1e-9));
}

/** Minimum consecutive attended sessions needed to reach the threshold; null if unreachable. */
export function classesToReachThreshold(attended: number, held: number, thresholdPercent: number): number | null {
  const threshold = Math.min(100, Math.max(0, thresholdPercent)) / 100;
  if (held <= 0 || attended / held >= threshold) return 0;
  if (threshold >= 1) return null;
  if (threshold <= 0) return 0;
  return Math.max(0, Math.ceil((threshold * held - attended) / (1 - threshold) - 1e-9));
}
