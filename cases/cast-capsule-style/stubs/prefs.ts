// 边界替身：@kit.ArkData 的 preferences（内存实现，put/flush 立即生效，同 Android apply 的可见性）。
// 只替身平台面：文件按 name 复用、getSync 缺省值、ValueType 只支持 string。
type PrefsMap = Map<string, string | number | boolean>;

export class MemoryPreferences {
    private readonly values: PrefsMap = new Map<string, string | number | boolean>();

    getSync(key: string, defValue: unknown): unknown {
        const found = this.values.get(key);
        return found === undefined ? defValue : found;
    }

    put(key: string, value: string | number | boolean): Promise<void> {
        this.values.set(key, value);
        return Promise.resolve();
    }

    flush(): Promise<void> {
        return Promise.resolve();
    }

    delete(key: string): Promise<void> {
        this.values.delete(key);
        return Promise.resolve();
    }

    keys(): string[] {
        const out: string[] = [];
        for (const key of this.values.keys()) out.push(key);
        out.sort();
        return out;
    }
}

export class MemoryContext {
    private readonly files: Map<string, MemoryPreferences> = new Map<string, MemoryPreferences>();

    getPreferencesSync(_context: unknown, options: { name: string }): MemoryPreferences {
        const existing = this.files.get(options.name);
        if (existing !== undefined) return existing;
        const created = new MemoryPreferences();
        this.files.set(options.name, created);
        return created;
    }

    count(): number {
        return this.files.size;
    }

    peek(name: string): MemoryPreferences | null {
        const found = this.files.get(name);
        return found === undefined ? null : found;
    }
}

export const preferences = {
    getPreferencesSync(context: MemoryContext, options: { name: string }): MemoryPreferences {
        return context.getPreferencesSync(context, options);
    },
    Options: undefined,
};
