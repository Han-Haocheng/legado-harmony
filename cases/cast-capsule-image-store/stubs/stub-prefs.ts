// 平台替身：@kit.ArkData 的 preferences（内存）。只有 raw()/set() 会用到；本 case 的场景不碰序列化。
export class MemoryPreferences {
  private values: Map<string, string> = new Map<string, string>();

  getSync(key: string, def: string): string {
    const value = this.values.get(key);
    return value === undefined ? def : value;
  }

  putSync(key: string, value: string): void {
    this.values.set(key, value);
  }

  flush(): Promise<void> {
    return Promise.resolve();
  }
}

export class MemoryContext {
  filesDir: string;
  private prefsCache: Map<string, MemoryPreferences> = new Map<string, MemoryPreferences>();

  constructor(filesDir: string) {
    this.filesDir = filesDir;
  }

  getPreferencesSync(_context: MemoryContext, options: { name: string }): MemoryPreferences {
    const cached = this.prefsCache.get(options.name);
    if (cached !== undefined) {
      return cached;
    }
    const created = new MemoryPreferences();
    this.prefsCache.set(options.name, created);
    return created;
  }
}

export const preferences = {
  getPreferencesSync(context: MemoryContext, options: { name: string }): MemoryPreferences {
    return context.getPreferencesSync(context, options);
  },
};
