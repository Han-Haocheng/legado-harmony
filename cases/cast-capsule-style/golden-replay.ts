// golden 侧重放：从**产品 .ets**（经 run.mjs 转出的 .ts）按上游 harness 的同一批场景产出 actual.json。
// 输出契约与 JVM golden 一致：[{scenario, pages:[{text}]}]；scenario 名与行文本必须与 harness/Main.kt 逐字节相同。
import { CastCapsuleStyle } from './CastCapsuleStyle.ts';

interface Page { text: string }
interface Scenario { scenario: string; pages: Page[] }

const out: Scenario[] = [];

function rec(scenario: string, text: string): void {
    out.push({ scenario, pages: [{ text }] });
}

function fieldsOf(s: CastCapsuleStyle): string {
    return 'cornerRadius=' + s.cornerRadius + '|bgColor=' + s.bgColor + '|bgColorNight=' + s.bgColorNight +
        '|bgImage=' + s.bgImage + '|bgImageNight=' + s.bgImageNight + '|avatarRadius=' + s.avatarRadius +
        '|avatarScale=' + s.avatarScale + '|avatarDx=' + s.avatarDx + '|avatarDy=' + s.avatarDy +
        '|showAvatar=' + s.showAvatar + '|showName=' + s.showName + '|showPool=' + s.showPool;
}

const d = new CastCapsuleStyle();

// s1 12 个字段的默认值（声明序）
rec('s1_defaults', fieldsOf(d));

// s2 产品侧 toJson 的键序：应与上游 @SerializedName 声明序逐项相同（键名 = 字段名，无别名）
const raw: Record<string, Object | null> = JSON.parse(d.toJson()) as Record<string, Object | null>;
const keys: string[] = Object.keys(raw);
rec('s2_keyOrder', keys.map((k: string) => k + '=' + k).join(','));

// s3 isDefault：默认实例 / Default 常量都是 true，且 Default 是同一实例
rec('s3_isDefault', 'fresh=' + d.isDefault() + '|constant=' + CastCapsuleStyle.Default.isDefault() +
    '|sameInstance=' + (CastCapsuleStyle.Default === CastCapsuleStyle.Default));

// s4 逐字段改动后 isDefault 必须为 false（12 行，声明序）
function variant(mut: (x: CastCapsuleStyle) => void): CastCapsuleStyle {
    const copy: CastCapsuleStyle = d.clone();
    mut(copy);
    return copy;
}
const variants: CastCapsuleStyle[] = [
    variant((x: CastCapsuleStyle) => { x.cornerRadius = x.cornerRadius + 1; }),
    variant((x: CastCapsuleStyle) => { x.bgColor = x.bgColor + 1; }),
    variant((x: CastCapsuleStyle) => { x.bgColorNight = x.bgColorNight + 1; }),
    variant((x: CastCapsuleStyle) => { x.bgImage = 'x'; }),
    variant((x: CastCapsuleStyle) => { x.bgImageNight = 'x'; }),
    variant((x: CastCapsuleStyle) => { x.avatarRadius = x.avatarRadius + 1; }),
    variant((x: CastCapsuleStyle) => { x.avatarScale = x.avatarScale + 1; }),
    variant((x: CastCapsuleStyle) => { x.avatarDx = x.avatarDx + 1; }),
    variant((x: CastCapsuleStyle) => { x.avatarDy = x.avatarDy + 1; }),
    variant((x: CastCapsuleStyle) => { x.showAvatar = !x.showAvatar; }),
    variant((x: CastCapsuleStyle) => { x.showName = !x.showName; }),
    variant((x: CastCapsuleStyle) => { x.showPool = !x.showPool; }),
];
rec('s4_fieldWiseNotDefault', variants.map((x: CastCapsuleStyle) => String(x.isDefault())).join(','));

// s5 backgroundColor：日间取 bgColor；夜间有值取 bgColorNight，0 回落 bgColor
const c1: CastCapsuleStyle = new CastCapsuleStyle(100, 5, 0);
const c2: CastCapsuleStyle = new CastCapsuleStyle(100, 5, 9);
const c3: CastCapsuleStyle = new CastCapsuleStyle(100, 0, 9);
const c4: CastCapsuleStyle = new CastCapsuleStyle(100, 0, 0);
rec('s5_bgColor', 'day=' + c1.backgroundColor(false) + '|nightFallback=' + c1.backgroundColor(true) +
    '|night=' + c2.backgroundColor(true) + '|nightOnly=' + c3.backgroundColor(true) +
    '|bothZero=' + c4.backgroundColor(true));

// s6 backgroundImage：夜间空串回落日间图
const i1: CastCapsuleStyle = new CastCapsuleStyle(100, 0, 0, 'd', '');
const i2: CastCapsuleStyle = new CastCapsuleStyle(100, 0, 0, 'd', 'n');
const i3: CastCapsuleStyle = new CastCapsuleStyle(100, 0, 0, '', 'n');
const i4: CastCapsuleStyle = new CastCapsuleStyle(100, 0, 0, '', '');
rec('s6_bgImage', 'day=' + i1.backgroundImage(false) + '|nightFallback=' + i1.backgroundImage(true) +
    '|night=' + i2.backgroundImage(true) + '|nightOnly=' + i3.backgroundImage(true) +
    '|bothEmpty=' + i4.backgroundImage(true));

// s7 safe：null 回 Default（同一实例），非空原样返回
const kept: CastCapsuleStyle = new CastCapsuleStyle(1);
rec('s7_safe', 'nullDefault=' + (CastCapsuleStyle.safe(null) === CastCapsuleStyle.Default) +
    '|keeps=' + (CastCapsuleStyle.safe(kept) === kept));

// s8 copy()/clone()：字段值逐个照抄
const src: CastCapsuleStyle = d.clone();
src.bgColor = 7;
src.showName = false;
rec('s8_copy', fieldsOf(src.clone()));

process.stdout.write(JSON.stringify(out));
