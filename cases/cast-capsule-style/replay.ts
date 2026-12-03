// 重放用例：直接吃 run.mjs 从**产品 .ets** 转出的 build/*.ts（不读 cases 里的转写副本）。
// 期望值一律写成上游字面量（不是 import 产品常量），这样默认值/键名/夜间回退被改坏时用例才会变红。
import { CastCapsuleStyle } from './CastCapsuleStyle.ts';
import { CastCapsuleStyleStore } from './CastCapsuleStyleStore.ts';
import { MemoryContext } from './stub-prefs.ts';
import { ReadSessionState } from './stub-night.ts';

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

function fields(style: CastCapsuleStyle): string {
    return [
        style.cornerRadius, style.bgColor, style.bgColorNight, style.bgImage, style.bgImageNight,
        style.avatarRadius, style.avatarScale, style.avatarDx, style.avatarDy,
        style.showAvatar, style.showName, style.showPool,
    ].join('|');
}

function disk(pref: MemoryContext, name: string): string {
    const file = pref.peek('cast_prefs');
    if (file === null) return '';
    return String(file.getSync(name, ''));
}

function diskKeys(pref: MemoryContext): string {
    const file = pref.peek('cast_prefs');
    if (file === null) return '';
    return file.keys().join(',');
}

const DEFAULT_FIELDS = '100|0|0|||100|100|0|0|true|true|true';
const ROLE_FIELDS = '40|11|0|||80|120|10|-5|false|true|false';
const ROLE_DISK = '{"cornerRadius":40,"bgColor":11,"bgColorNight":0,"bgImage":"","bgImageNight":"","avatarRadius":80,"avatarScale":120,"avatarDx":10,"avatarDy":-5,"showAvatar":false,"showName":true,"showPool":false}';

async function main(): Promise<void> {
    const ctx = new MemoryContext();
    CastCapsuleStyleStore.resetCache();
    CastCapsuleStyleStore.install(ctx as unknown as object);

    // ---- a) 空库读：三个键都取默认样式（12 字段逐个断言）+ 只开 1 个 prefs 文件 + 盘上空 + signature 0 ----
    const empty = CastCapsuleStyleStore.raw('role');
    expect('a.defaultFields', DEFAULT_FIELDS, fields(empty));
    expect('a.placeholderDefault', DEFAULT_FIELDS, fields(CastCapsuleStyleStore.raw('placeholder')));
    expect('a.bgmDefault', DEFAULT_FIELDS, fields(CastCapsuleStyleStore.raw('bgm')));
    expect('a.types', 'role|placeholder|bgm', CastCapsuleStyleStore.TYPES.join('|'));
    // 断言被测对象：store 的 prefs 文件名必须是上游的 "cast_prefs"（配合下面 a.prefsCount=1，即「只开一个 cast_prefs 文件」）
    expect('a.prefsFile', 'cast_prefs', CastCapsuleStyleStore.PREFS);
    expect('a.prefsCount', '1', String(ctx.count()));
    expect('a.diskEmpty', '', diskKeys(ctx));
    expect('a.signature', '0', String(CastCapsuleStyleStore.signature));

    // ---- b) 三键读写：写 role → 盘上键名 + JSON 字面量 + 读回一致；其余两键互不影响 ----
    await CastCapsuleStyleStore.set('role', new CastCapsuleStyle(40, 11, 0, '', '', 80, 120, 10, -5, false, true, false));
    expect('b.signatureAfter1', '1', String(CastCapsuleStyleStore.signature));
    expect('b.diskKey', 'capsuleStyle_role', diskKeys(ctx));
    expect('b.diskJson', ROLE_DISK, disk(ctx, 'capsuleStyle_role'));
    expect('b.readBack', ROLE_FIELDS, fields(CastCapsuleStyleStore.raw('role')));
    expect('b.currentDay', ROLE_FIELDS, fields(CastCapsuleStyleStore.current('role')));
    expect('b.parseRoundTrip', ROLE_FIELDS, fields(CastCapsuleStyle.fromJson(ROLE_DISK) as CastCapsuleStyle));
    expect('b.otherKeysStillDefault', DEFAULT_FIELDS, fields(CastCapsuleStyleStore.raw('bgm')));
    await CastCapsuleStyleStore.set('bgm', new CastCapsuleStyle(0, 3, 0, '', '', 100, 100, 0, 0, false, false, false));
    expect('b.roleUntouched', ROLE_DISK, disk(ctx, 'capsuleStyle_role'));
    expect('b.bgmDisk', '{"cornerRadius":0,"bgColor":3,"bgColorNight":0,"bgImage":"","bgImageNight":"","avatarRadius":100,"avatarScale":100,"avatarDx":0,"avatarDy":0,"showAvatar":false,"showName":false,"showPool":false}',
        disk(ctx, 'capsuleStyle_bgm'));
    expect('b.keysAfterTwo', 'capsuleStyle_bgm,capsuleStyle_role', diskKeys(ctx));

    // ---- c) signature 自增：连续两次写差值 = 1；reset 也 +1；计数不进 prefs ----
    const before = CastCapsuleStyleStore.signature;
    await CastCapsuleStyleStore.set('placeholder', new CastCapsuleStyle());
    expect('c.delta', '1', String(CastCapsuleStyleStore.signature - before));
    const beforeReset = CastCapsuleStyleStore.signature;
    await CastCapsuleStyleStore.reset('role');
    expect('c.resetDelta', '1', String(CastCapsuleStyleStore.signature - beforeReset));
    expect('c.resetValues', DEFAULT_FIELDS, fields(CastCapsuleStyleStore.raw('role')));
    expect('c.resetDisk', '{"cornerRadius":100,"bgColor":0,"bgColorNight":0,"bgImage":"","bgImageNight":"","avatarRadius":100,"avatarScale":100,"avatarDx":0,"avatarDy":0,"showAvatar":true,"showName":true,"showPool":true}',
        disk(ctx, 'capsuleStyle_role'));
    expect('c.signatureNotPersisted', 'capsuleStyle_bgm,capsuleStyle_placeholder,capsuleStyle_role', diskKeys(ctx));

    // ---- d) 夜间 resolved：夜间值优先，未设（0/空串）回落日间值，折叠后夜间字段清零 ----
    await CastCapsuleStyleStore.set('role', new CastCapsuleStyle(100, 7, 9, 'day.png', 'night.png', 100, 100, 0, 0, true, true, true));
    ReadSessionState.night = false;
    const day = CastCapsuleStyleStore.current('role');
    expect('d.dayColor', '7', String(day.bgColor));
    expect('d.dayImage', 'day.png', day.bgImage);
    expect('d.dayCleared', '0|', String(day.bgColorNight) + '|' + day.bgImageNight);
    ReadSessionState.night = true;
    const night = CastCapsuleStyleStore.current('role');
    expect('d.nightColor', '9', String(night.bgColor));
    expect('d.nightImage', 'night.png', night.bgImage);
    expect('d.nightCleared', '0|', String(night.bgColorNight) + '|' + night.bgImageNight);
    await CastCapsuleStyleStore.set('placeholder', new CastCapsuleStyle(100, 5, 0, 'only-day.png', '', 100, 100, 0, 0, true, true, true));
    const fallback = CastCapsuleStyleStore.current('placeholder');
    expect('d.nightFallbackColor', '5', String(fallback.bgColor));
    expect('d.nightFallbackImage', 'only-day.png', fallback.bgImage);
    ReadSessionState.night = false;
    expect('d.backToDay', '5', String(CastCapsuleStyleStore.current('placeholder').bgColor));

    // ---- e) resolved 缓存：同 signature + 同模式返回同一实例；写一次后必须换新实例 ----
    ReadSessionState.night = true;
    const cached1 = CastCapsuleStyleStore.current('role');
    const cached2 = CastCapsuleStyleStore.current('role');
    expect('e.cacheSameInstance', 'true', String(cached1 === cached2));
    await CastCapsuleStyleStore.set('role', new CastCapsuleStyle(100, 1, 2, '', '', 100, 100, 0, 0, true, true, true));
    const afterWrite = CastCapsuleStyleStore.current('role');
    expect('e.cacheInvalidated', 'false', String(afterWrite === cached1));
    expect('e.recomputed', '2', String(afterWrite.bgColor));

    // ---- g) fromJson：缺字段取默认 / 坏 JSON / 空串 / null 一律 null（调用侧回落 Default）----
    // 上游口径：GSON.fromJson（旁证见 README「Gson 语义旁证」：真 gson 2.14.0 对缺字段取 data class 默认值、坏 JSON 抛）
    expect('g.missingFields', '42|0|0|||100|100|0|0|true|true|true',
        fields(CastCapsuleStyle.fromJson('{"cornerRadius":42}') as CastCapsuleStyle));
    expect('g.badJson', 'true', String(CastCapsuleStyle.fromJson('{bad') === null));
    expect('g.emptyJson', 'true', String(CastCapsuleStyle.fromJson('') === null));
    expect('g.nullJson', 'true', String(CastCapsuleStyle.fromJson(null) === null));

    // ---- f) isDefault / Default / safe：跟「从没设过」逐字段一致 ----
    expect('f.defaultIsDefault', 'true', String(new CastCapsuleStyle().isDefault()));
    expect('f.defaultConstant', DEFAULT_FIELDS, fields(CastCapsuleStyle.Default));
    expect('f.notDefault', 'false', String(new CastCapsuleStyle(1).isDefault()));
    expect('f.safeNull', 'true', String(CastCapsuleStyle.safe(null) === CastCapsuleStyle.Default));
    const kept = new CastCapsuleStyle(1);
    expect('f.safeKeeps', 'true', String(CastCapsuleStyle.safe(kept) === kept));

    const failed = checks.filter((c) => !c.pass);
    const out = { pass: failed.length === 0, total: checks.length, failed: failed.length, checks };
    process.stdout.write(JSON.stringify(out));
}

main().catch((error) => {
    process.stdout.write(JSON.stringify({ pass: false, total: checks.length, failed: checks.length + 1,
        checks, error: String(error && error.message ? error.message : error) }));
});
