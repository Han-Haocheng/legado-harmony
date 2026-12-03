/**
 * 朗读胶囊的行内几何（前端面）。
 *
 * 上游（pin 2e2c63c3）：
 *   feature/reader/core/cast/CastCapsuleGeometry.kt  130 行 → CastCapsuleGeometry（10 个比例常量 + 8 个函数）
 *   feature/reader/core/cast/CastCapsuleStyle.kt:32-68 的 5 个几何方法 → CastCapsuleStyleGeometry（静态转发）
 *
 * 归属（2026-12-03 审查裁决 ③，见 docs/facts/cast-capsule-style-screen-inventory.md §0.1）：
 *   本屏的几何是「算位置」（avatarLeft / avatarDiameter / avatarCenterOffset），按 AGENTS.md §2 的 Q1
 *   直接落前端面，由本屏卡实现；卡 A 只交付 12 字段模型与存储，不补几何。
 *
 * 为什么单独成文件（不内联成私有常量）：上游把同一份实现给三处消费 —— 预览、正文绘制
 *   （ReaderCanvasSurface.drawRoleCast）、排版测量（LegacyReaderChapterPaginator）。后两处本端尚未移植；
 *   它们将来**必须 import 本文件**，否则三处各抄一遍必然走样。
 *
 * 【替身失效范围】（PORTING.md 硬条件 ①）：正文绘制与排版测量未移植，所以「预览 / 正文 / 测量同源」
 *   这条上游设计意图在本端**当前不成立**。本文件只保证「预览内部自洽 + 与上游公式同式」。
 *
 * 文本宽（labelWidthPx / poolWidthPx）一律作为入参：上游用 Paint.measureText，ArkTS 没有同一套
 *   测量能力（arkts-three-layer-spec §1 第三层），本端不做文本测量。
 */
import { CastCapsuleStyle } from '../../../../feature/reader/core/cast/CastCapsuleStyle';

/**
 * 上游 object CastCapsuleGeometry：角色胶囊的行内几何。
 * 全部以「正文字号 fontSizePx」为基准 → 胶囊随字号设置自动缩放。
 */
export class CastCapsuleGeometry {
    /** 上游 L11 const val heightRatio = 1.35f：胶囊高 = 字号 × 1.35。 */
    static readonly heightRatio: number = 1.35;
    /** 上游 L14 const val textScale = 0.8f：标签字号 = 字号 × 0.8。 */
    static readonly textScale: number = 0.8;
    /** 上游 L17 const val avatarRatio = 0.66f：头像直径 = 胶囊高 × 0.66。 */
    static readonly avatarRatio: number = 0.66;
    /** 上游 L20 const val gapRatio = 0.14f：头像与标签间距 = 胶囊高 × 0.14。 */
    static readonly gapRatio: number = 0.14;
    /** 上游 L23 const val padRatio = 0.24f：左右内边距 = 胶囊高 × 0.24。 */
    static readonly padRatio: number = 0.24;
    /** 上游 L26 const val poolScale = 0.75f：池标签字号 = 标签字号 × 0.75。 */
    static readonly poolScale: number = 0.75;
    /** 上游 L29 const val poolGapRatio = 0.08f：名字与池小字间距 = 胶囊高 × 0.08。 */
    static readonly poolGapRatio: number = 0.08;
    /** 上游 L32 const val tailRatio = 0.16f：占位胶囊尾部呼吸 = 胶囊高 × 0.16。 */
    static readonly tailRatio: number = 0.16;
    /** 上游 L35 const val effectRatio = 0.34f：变声器标记宽 = 胶囊高 × 0.34。 */
    static readonly effectRatio: number = 0.34;
    /** 上游 L38 const val effectGapRatio = 0.1f：池小字/名字与变声器标记的间隙 = 胶囊高 × 0.1。 */
    static readonly effectGapRatio: number = 0.1;

    /** 上游 L72 private const val BGM_NOTE = "♪"：配乐胶囊的前缀音符。 */
    private static readonly BGM_NOTE: string = '♪';

    /** 上游 L40 fun heightPx(fontSizePx)：胶囊高。 */
    static heightPx(fontSizePx: number): number {
        return fontSizePx * CastCapsuleGeometry.heightRatio;
    }

    /** 上游 L43-51 fun textLeftPx(heightPx, style)：头像块之后文字该从哪儿起。 */
    static textLeftPx(heightPx: number, style: CastCapsuleStyle): number {
        if (!style.showAvatar) {
            return heightPx * CastCapsuleGeometry.padRatio;
        }
        return Math.max(
            heightPx * CastCapsuleGeometry.padRatio,
            CastCapsuleStyleGeometry.avatarLeft(style, heightPx)
                + CastCapsuleStyleGeometry.avatarDiameter(style, heightPx)
                + heightPx * CastCapsuleGeometry.gapRatio
        );
    }

    /** 上游 L54-59 fun poolLeftPx(heightPx, style, nameWidthPx)：名字之后池小字该从哪儿起。 */
    static poolLeftPx(heightPx: number, style: CastCapsuleStyle, nameWidthPx: number): number {
        const base: number = CastCapsuleGeometry.textLeftPx(heightPx, style);
        return style.showName
            ? base + nameWidthPx + heightPx * CastCapsuleGeometry.poolGapRatio
            : base;
    }

    /** 上游 L65-66 fun bgmLabel(poolName)：配乐胶囊文案「♪ 声音池名」，池名为空只留 ♪。 */
    static bgmLabel(poolName: string): string {
        return poolName.trim().length === 0
            ? CastCapsuleGeometry.BGM_NOTE
            : CastCapsuleGeometry.BGM_NOTE + ' ' + poolName;
    }

    /** 上游 L69-70 fun bgmWidthPx(fontSizePx, labelWidthPx)：与角色胶囊同款（无头像、无池小字）。 */
    static bgmWidthPx(fontSizePx: number, labelWidthPx: number): number {
        return CastCapsuleGeometry.widthOf(fontSizePx, labelWidthPx, 0, false);
    }

    /** 上游 L79-84 fun isAvatarOnly(style, hasPoolText, withEffect)：只剩头像。 */
    static isAvatarOnly(style: CastCapsuleStyle, hasPoolText: boolean, withEffect: boolean): boolean {
        return style.showAvatar && !style.showName
            && !(style.showPool && hasPoolText) && !withEffect;
    }

    /**
     * 上游 L92-114 fun widthOf(...)：胶囊总宽。
     * 只剩头像时宽 = 高（正方形）；否则 2×内边距 + 头像引导 + 名字 + 池小字 + 变声器标记 + 占位尾部。
     * 两个默认值照抄上游（withEffect = false，style = CastCapsuleStyle.Default）。
     */
    static widthOf(fontSizePx: number, labelWidthPx: number, poolWidthPx: number, withAvatar: boolean,
        withEffect: boolean = false, style: CastCapsuleStyle = CastCapsuleStyle.Default): number {
        const h: number = CastCapsuleGeometry.heightPx(fontSizePx);
        const hasAvatar: boolean = withAvatar && style.showAvatar;
        if (hasAvatar && CastCapsuleGeometry.isAvatarOnly(style, poolWidthPx > 0, withEffect)) {
            return h;
        }
        const lead: number = hasAvatar
            ? CastCapsuleGeometry.textLeftPx(h, style) - h * CastCapsuleGeometry.padRatio
            : 0;
        const name: number = style.showName ? labelWidthPx : 0;
        const pool: number = style.showPool && poolWidthPx > 0
            ? h * CastCapsuleGeometry.poolGapRatio + poolWidthPx
            : 0;
        const tail: number = withAvatar ? 0 : h * CastCapsuleGeometry.tailRatio;
        const badge: number = withEffect
            ? h * (CastCapsuleGeometry.effectRatio + CastCapsuleGeometry.effectGapRatio)
            : 0;
        return h * CastCapsuleGeometry.padRatio * 2 + lead + name + pool + badge + tail;
    }

    /** 上游 L126-129 fun placeholderWidthPx(fontSizePx, style)：未分配占位胶囊宽 = 高。 */
    static placeholderWidthPx(fontSizePx: number,
        style: CastCapsuleStyle = CastCapsuleStyle.Default): number {
        return CastCapsuleGeometry.heightPx(fontSizePx);
    }
}

/**
 * 上游 CastCapsuleStyle.kt:32-68 的 5 个几何方法。
 *
 * 上游是成员方法（style.avatarLeft(height)），本端不改 feature/ 下的模型类，改为静态函数
 * CastCapsuleStyleGeometry.avatarLeft(style, height)：公式与夹取语义逐字照抄，只把接收者换成首参。
 * **不得**在别处再抄一遍夹取公式。
 */
export class CastCapsuleStyleGeometry {
    /** 上游 Style L81 const val FULL = 100。 */
    static readonly FULL: number = 100;
    /** 上游 Style L82 const val SHIFT_FULL = 50。 */
    static readonly SHIFT_FULL: number = 50;
    /** 上游 Style L85 const val AVATAR_SCALE_MIN = 30。 */
    static readonly AVATAR_SCALE_MIN: number = 30;
    /** 上游 Style L86 const val AVATAR_SCALE_MAX = 150。 */
    static readonly AVATAR_SCALE_MAX: number = 150;

    /** 上游 Style L32-33 fun cornerPx(height)：100 时正好是高的一半。 */
    static cornerPx(style: CastCapsuleStyle, height: number): number {
        return height / 2 * (CastCapsuleStyleGeometry.clamp(style.cornerRadius, 0,
            CastCapsuleStyleGeometry.FULL) / CastCapsuleStyleGeometry.FULL);
    }

    /** 上游 Style L36-37 fun avatarCornerPx(diameter)：100 = 圆，0 = 直角方块。 */
    static avatarCornerPx(style: CastCapsuleStyle, diameter: number): number {
        return diameter / 2 * (CastCapsuleStyleGeometry.clamp(style.avatarRadius, 0,
            CastCapsuleStyleGeometry.FULL) / CastCapsuleStyleGeometry.FULL);
    }

    /** 上游 Style L40-42 fun avatarDiameter(height)：唯一取法，测量侧与绘制侧都从这里拿。 */
    static avatarDiameter(style: CastCapsuleStyle, height: number): number {
        return height * CastCapsuleGeometry.avatarRatio
            * (CastCapsuleStyleGeometry.clamp(style.avatarScale, CastCapsuleStyleGeometry.AVATAR_SCALE_MIN,
                CastCapsuleStyleGeometry.AVATAR_SCALE_MAX) / CastCapsuleStyleGeometry.FULL);
    }

    /** 上游 Style L52-56 fun avatarLeft(height)：夹到「头像右沿不出胶囊」。 */
    static avatarLeft(style: CastCapsuleStyle, height: number): number {
        const diameter: number = CastCapsuleStyleGeometry.avatarDiameter(style, height);
        const raw: number = (height - diameter) / 2
            + height * style.avatarDx / CastCapsuleStyleGeometry.SHIFT_FULL;
        return CastCapsuleStyleGeometry.clamp(raw, 0, Math.max(0, height - diameter));
    }

    /** 上游 Style L65-68 fun avatarCenterOffset(height)：夹到 ±(h-d)/2。 */
    static avatarCenterOffset(style: CastCapsuleStyle, height: number): number {
        const room: number = (height - CastCapsuleStyleGeometry.avatarDiameter(style, height)) / 2;
        const raw: number = height * style.avatarDy / CastCapsuleStyleGeometry.SHIFT_FULL;
        return CastCapsuleStyleGeometry.clamp(raw, -room, room);
    }

    /** 上游 Kotlin coerceIn(min, max)：min > max 时 Kotlin 抛错，这里按 min 兜底。 */
    private static clamp(value: number, min: number, max: number): number {
        if (value < min) {
            return min;
        }
        return value > max ? max : value;
    }
}
