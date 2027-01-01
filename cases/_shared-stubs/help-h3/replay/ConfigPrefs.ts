// case 替身：ConfigPrefs 的类型兼容读（与产品 ConfigPrefs.ets 同口径的最小面）
export type ConfigValue = string | number | boolean | string[] | null;
export interface ConfigPrefs {
  get(key: string): ConfigValue | undefined;
  has(key: string): boolean;
  keys(): string[];
}
function isIntegerString(raw: string): boolean {
  if (raw.length === 0) { return false; }
  let index: number = 0;
  const first: string = raw.charAt(0);
  if (first === '+' || first === '-') {
    index = 1;
    if (raw.length === 1) { return false; }
  }
  for (let i: number = index; i < raw.length; i++) {
    const ch: string = raw.charAt(i);
    if (ch < '0' || ch > '9') { return false; }
  }
  return true;
}
export function compatDsStringOrNull(prefs: ConfigPrefs, key: string): string | null {
  const raw: ConfigValue | undefined = prefs.get(key);
  if (typeof raw === 'string') { return raw; }
  if (typeof raw === 'number' || typeof raw === 'boolean') { return String(raw); }
  return null;
}
export function compatDsString(prefs: ConfigPrefs, key: string, defaultValue: string): string {
  const value: string | null = compatDsStringOrNull(prefs, key);
  return value === null ? defaultValue : value;
}
export function compatDsInt(prefs: ConfigPrefs, key: string, defaultValue: number): number {
  const raw: ConfigValue | undefined = prefs.get(key);
  if (typeof raw === 'number') { return Math.trunc(raw); }
  if (typeof raw === 'string' && isIntegerString(raw)) { return Math.trunc(Number(raw)); }
  return defaultValue;
}
export function compatDsLong(prefs: ConfigPrefs, key: string, defaultValue: number): number {
  const raw: ConfigValue | undefined = prefs.get(key);
  if (typeof raw === 'number') { return Math.trunc(raw); }
  if (typeof raw === 'string' && isIntegerString(raw)) { return Math.trunc(Number(raw)); }
  return defaultValue;
}
export function compatDsBoolean(prefs: ConfigPrefs, key: string, defaultValue: boolean): boolean {
  const raw: ConfigValue | undefined = prefs.get(key);
  if (typeof raw === 'boolean') { return raw; }
  if (typeof raw === 'string') {
    if (raw === 'true' || raw === '1') { return true; }
    if (raw === 'false' || raw === '0') { return false; }
    return defaultValue;
  }
  if (typeof raw === 'number') {
    const intValue: number = Math.trunc(raw);
    if (intValue === 1) { return true; }
    if (intValue === 0) { return false; }
    return defaultValue;
  }
  return defaultValue;
}