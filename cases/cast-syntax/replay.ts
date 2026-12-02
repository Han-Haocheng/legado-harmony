// 重放用例：直接吃 run.mjs 从**产品 .ets** 转出的 build/*.ts（不读 cases 里的转写副本）。
// 期望值一律写成上游字面量（不是 import 常量），这样默认值/校验被改坏时用例才会变红。
import { CastSyntaxStore, Config, ValidationError } from './CastSyntaxStore.ts';
import { CastSyntaxHolder } from './CastMarkers.ts';
import { MemoryContext } from './stub-prefs.ts';

interface Check {
    name: string;
    pass: boolean;
    expected: string;
    actual: string;
}

const checks: Check[] = [];

function expect(name: string, expected: string, actual: string): void {
    checks.push({ name, pass: expected === actual, expected, actual });
}

async function snapshot(ctx: MemoryContext): Promise<string> {
    const pref = ctx.peek('cast_prefs');
    if (pref === null) return '';
    const keys: string[] = pref.keys();
    const parts: string[] = [];
    for (const key of keys) parts.push(key + '=' + String(pref.getSync(key, '')));
    return parts.join('|');
}

async function main(): Promise<void> {
    // ---- a) 空库读：4 个默认值 + holder 推送 + 只开 1 个 prefs 文件 ----
    const ctx = new MemoryContext();
    CastSyntaxStore.install(ctx as unknown as object);
    const first = CastSyntaxStore.current();
    expect('a.markStart', '<<', first.markStart);
    expect('a.markEnd', '>>', first.markEnd);
    expect('a.poolStart', '（', first.poolStart);
    expect('a.poolEnd', '）', first.poolEnd);
    expect('a.holderSame', 'true', String(CastSyntaxHolder.current === first));
    expect('a.prefsCount', '1', String(ctx.count()));
    expect('a.emptyDisk', '', await snapshot(ctx));

    // ---- d) preview 固定输出 ----
    expect('d.previewDefault', '<<张三（男青年）>>', CastSyntaxStore.preview(new Config()));
    expect('d.previewCustom', '【张三(男青年)】',
        CastSyntaxStore.preview(new Config('【', '】', '(', ')')));

    // ---- b) 写入合法值 → 读回一致（内存 cache / config / 盘上 / holder） ----
    const legal = new Config('[[', ']]', '{{', '}}');
    expect('b.save', 'NONE', ValidationError[await CastSyntaxStore.save(legal)]);
    const after = CastSyntaxStore.current();
    expect('b.readBack', '[[|]]|{{|}}', [after.markStart, after.markEnd, after.poolStart, after.poolEnd].join('|'));
    const cfg = CastSyntaxStore.config();
    expect('b.config', '[[|]]|{{|}}', [cfg.markStart, cfg.markEnd, cfg.poolStart, cfg.poolEnd].join('|'));
    // 键按字典序（与 golden s7 的 keys=castMarkEnd,castMarkStart,castPoolEnd,castPoolStart 同序）
    expect('b.disk', 'castMarkEnd=]]|castMarkStart=[[|castPoolEnd=}}|castPoolStart={{', await snapshot(ctx));
    expect('b.holderPushed', '[[', CastSyntaxHolder.current.markStart);

    // ---- c) 三类非法（空 / 超 4 字符 / 两键相同）→ 被拒且盘上值不变 ----
    const before = await snapshot(ctx);
    expect('c.empty', 'EMPTY', ValidationError[await CastSyntaxStore.save(new Config('', ']]', '{{', '}}'))]);
    expect('c.blank', 'EMPTY', ValidationError[await CastSyntaxStore.save(new Config('[[', '   ', '{{', '}}'))]);
    expect('c.tooLong', 'TOO_LONG', ValidationError[await CastSyntaxStore.save(new Config('[[[[[', ']]', '{{', '}}'))]);
    expect('c.dupPool', 'DUPLICATED', ValidationError[await CastSyntaxStore.save(new Config('[[', ']]', '[[', '}}'))]);
    expect('c.dupPair', 'DUPLICATED', ValidationError[await CastSyntaxStore.save(new Config('[[', '[[', '{{', '}}'))]);
    expect('c.diskUnchanged', before, await snapshot(ctx));
    const stillOld = CastSyntaxStore.current();
    expect('c.cacheUnchanged', '[[|]]|{{|}}',
        [stillOld.markStart, stillOld.markEnd, stillOld.poolStart, stillOld.poolEnd].join('|'));

    // ---- 重置（= 上游 ViewModel 的 Reset：save(Config())） ----
    expect('r.reset', 'NONE', ValidationError[await CastSyntaxStore.reset()]);
    const reset = CastSyntaxStore.current();
    expect('r.resetValues', '<<|>>|（|）', [reset.markStart, reset.markEnd, reset.poolStart, reset.poolEnd].join('|'));

    const failed = checks.filter((c) => !c.pass);
    const out = { pass: failed.length === 0, total: checks.length, failed: failed.length, checks };
    process.stdout.write(JSON.stringify(out));
}

main().catch((error) => {
    process.stdout.write(JSON.stringify({ pass: false, total: checks.length, failed: checks.length + 1,
        checks, error: String(error && error.message ? error.message : error) }));
});
