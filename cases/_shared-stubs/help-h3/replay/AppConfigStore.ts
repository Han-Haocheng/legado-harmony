// case 替身：AppConfigStore 的最小内存面（help 批 H3 重放树共享）
const map: Map<string, string | number | boolean | string[] | null> = new Map();
class MemPrefs {
  get(key: string): string | number | boolean | string[] | null | undefined {
    return map.has(key) ? map.get(key) : undefined;
  }
  has(key: string): boolean { return map.has(key); }
  keys(): string[] {
    const out: string[] = [];
    map.forEach((_value: string | number | boolean | string[] | null, key: string): void => { out.push(key); });
    return out;
  }
}
const prefs = new MemPrefs();
export const stubPrefsState = map;
export class AppConfigStore {
  static get preferences(): MemPrefs { return prefs; }
  static putString(key: string, value: string | null): void {
    if (value === null) { map.delete(key); } else { map.set(key, value); }
  }
  static putInt(key: string, value: number): void { map.set(key, value); }
  static putLong(key: string, value: number): void { map.set(key, value); }
  static putBoolean(key: string, value: boolean): void { map.set(key, value); }
  static remove(key: string): void { map.delete(key); }
  static reset(): void { map.clear(); }
}