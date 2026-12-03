/**
 * 一颗胶囊的显示样式（数据面 1:1）。
 * 上游：app/src/main/java/io/legado/app/feature/reader/core/cast/CastCapsuleStyle.kt
 *
 * 结构映射（均为语言/平台构造差异，不是语义差异）：
 *   data class CastCapsuleStyle（12 个字段）        → export class（同名、同字段名、同类型、同默认值、同声明序）
 *   @SerializedName("…")                          → 省略：12 个注解值都与字段名逐字相同，写出的 JSON 键就是字段名
 *   companion object { const val FULL = 100, … }  → static readonly 常量（FULL / SHIFT_FULL / AVATAR_SCALE_MIN / AVATAR_SCALE_MAX）
 *   val Default = CastCapsuleStyle()              → static readonly Default
 *   fun safe(style: CastCapsuleStyle?): …         → static safe(style: CastCapsuleStyle | null)
 *   fun isDefault(): Boolean = this == Default    → 逐字段比较（ArkTS 无 data class 的结构相等）
 *   GSON.fromJson / toJson                        → static fromJson / toJson（键序 = 字段声明序；缺字段取默认）
 *
 * 转写面（重要）：本类的 5 个几何方法 **未转**——
 *   cornerPx / avatarCornerPx / avatarDiameter / avatarLeft / avatarCenterOffset。
 *   它们都要 CastCapsuleGeometry.avatarRatio（上游同包 CastCapsuleGeometry.kt = 0.66f；该文件 10 个常量 + 8 个函数），
 *   本仓 grep -rn 'CastCapsuleGeometry' entry/src/main/ets --include=*.ets = 2 命中且都是注释（0 实现），该几何类尚未移植；
 *   在本文件复制 0.66 会造出第二个真源，故不写，按缺口登记（几何单独成卡）。
 *
 * 口径（照抄上游头注释）：数值全部用百分比表达，正文字号怎么变比例关系都不变。
 *   圆角/头像圆角：100 = 现行那颗胶囊与圆形头像，0 = 矩形/直角；
 *   头像大小：100 = 现行那格（胶囊高 × 0.66）；位移以「胶囊高」为单位。
 *   这三条换算发生在未转的几何方法里，本类只存数值。
 */
export class CastCapsuleStyle {
    /** 上游 companion const val FULL = 100：百分比满值。 */
    static readonly FULL: number = 100;
    /** 上游 companion const val SHIFT_FULL = 50：位移满值（半颗胶囊高）。 */
    static readonly SHIFT_FULL: number = 50;
    /** 上游 companion const val AVATAR_SCALE_MIN = 30：头像大小可调下限。 */
    static readonly AVATAR_SCALE_MIN: number = 30;
    /** 上游 companion const val AVATAR_SCALE_MAX = 150：头像大小可调上限。 */
    static readonly AVATAR_SCALE_MAX: number = 150;

    /** 胶囊底板圆角百分比：100 = 现行那颗胶囊，0 = 矩形。默认 FULL。 */
    cornerRadius: number = 100;
    /** 底色，0 = 跟随主题（沿用正文反色派生的那层淡底）。 */
    bgColor: number = 0;
    /** 夜间底色，0 = 跟随主题（回落 bgColor）。 */
    bgColorNight: number = 0;
    /** 底图，空串 = 无底图。 */
    bgImage: string = '';
    /** 夜间底图，空串 = 无底图（回落 bgImage）。 */
    bgImageNight: string = '';
    /** 头像圆角百分比：100 = 圆，0 = 直角方块。默认 FULL。 */
    avatarRadius: number = 100;
    /** 头像直径相对现行那格（胶囊高 × 0.66）的百分比。默认 FULL。 */
    avatarScale: number = 100;
    /** 头像横向位移（单位：胶囊高 / SHIFT_FULL）。 */
    avatarDx: number = 0;
    /** 头像纵向位移（单位：胶囊高 / SHIFT_FULL）。 */
    avatarDy: number = 0;
    /** 只作用于角色胶囊：关掉的那一栏连宽度一起省掉，不是画了再藏。 */
    showAvatar: boolean = true;
    /** 同 showAvatar：名字一栏。 */
    showName: boolean = true;
    /** 同 showAvatar：池小字一栏。 */
    showPool: boolean = true;

    /**
     * 上游 data class 的构造（12 个参数都有默认值，调用侧可只传前几个）。
     * 默认值与字段声明处逐字相同（cornerRadius / avatarRadius / avatarScale = 100，其余见字段注释）。
     */
    constructor(
        cornerRadius: number = 100,
        bgColor: number = 0,
        bgColorNight: number = 0,
        bgImage: string = '',
        bgImageNight: string = '',
        avatarRadius: number = 100,
        avatarScale: number = 100,
        avatarDx: number = 0,
        avatarDy: number = 0,
        showAvatar: boolean = true,
        showName: boolean = true,
        showPool: boolean = true,
    ) {
        this.cornerRadius = cornerRadius;
        this.bgColor = bgColor;
        this.bgColorNight = bgColorNight;
        this.bgImage = bgImage;
        this.bgImageNight = bgImageNight;
        this.avatarRadius = avatarRadius;
        this.avatarScale = avatarScale;
        this.avatarDx = avatarDx;
        this.avatarDy = avatarDy;
        this.showAvatar = showAvatar;
        this.showName = showName;
        this.showPool = showPool;
    }

    /** 上游 data class 的 copy()。 */
    clone(): CastCapsuleStyle {
        return new CastCapsuleStyle(
            this.cornerRadius,
            this.bgColor,
            this.bgColorNight,
            this.bgImage,
            this.bgImageNight,
            this.avatarRadius,
            this.avatarScale,
            this.avatarDx,
            this.avatarDy,
            this.showAvatar,
            this.showName,
            this.showPool,
        );
    }

    /**
     * 上游 fun backgroundColor(isNight) =
     *   if (isNight) bgColorNight.takeIf { it != 0 } ?: bgColor else bgColor
     * 夜间且未设夜间色（0）时回落日间色。
     */
    backgroundColor(isNight: boolean): number {
        if (!isNight) {
            return this.bgColor;
        }
        return this.bgColorNight !== 0 ? this.bgColorNight : this.bgColor;
    }

    /**
     * 上游 fun backgroundImage(isNight) =
     *   if (isNight) bgImageNight.takeIf { it.isNotEmpty() } ?: bgImage else bgImage
     * 夜间且未设夜间图（空串）时回落日间图。
     */
    backgroundImage(isNight: boolean): string {
        if (!isNight) {
            return this.bgImage;
        }
        return this.bgImageNight.length > 0 ? this.bgImageNight : this.bgImage;
    }

    /** 上游 fun isDefault(): Boolean = this == Default：这一份跟「从没设过」完全一致。 */
    isDefault(): boolean {
        return this.cornerRadius === 100
            && this.bgColor === 0
            && this.bgColorNight === 0
            && this.bgImage === ''
            && this.bgImageNight === ''
            && this.avatarRadius === 100
            && this.avatarScale === 100
            && this.avatarDx === 0
            && this.avatarDy === 0
            && this.showAvatar
            && this.showName
            && this.showPool;
    }

    /**
     * 上游 GSON.toJson(style)（CastCapsuleStyleStore.set 的落盘形态）：
     * 键序 = 字段声明序，12 个字段全输出（GSON 默认省略 null，本类字段都非空，故与上游逐字节同形）。
     */
    toJson(): string {
        return JSON.stringify(this);
    }

    /**
     * 上游 runCatching { GSON.fromJson(text, CastCapsuleStyle::class.java) }（底层是 GSON.fromJsonObject）：
     * 空串 / 坏 JSON 返回 null（上游 getOrNull()），由调用侧决定回落 CastCapsuleStyle.Default；
     * 未知字段忽略，缺字段取 data class 默认值。
     */
    static fromJson(text: string | null): CastCapsuleStyle | null {
        if (text === null || text.trim().length === 0) {
            return null;
        }
        let parsed: Object | null = null;
        try {
            parsed = JSON.parse(text) as Object;
        } catch (error) {
            return null;
        }
        if (parsed === null || typeof parsed !== 'object') {
            return null;
        }
        const raw: Record<string, Object | null> = parsed as Record<string, Object | null>;
        return new CastCapsuleStyle(
            CastCapsuleStyle.intOf(raw['cornerRadius'], 100),
            CastCapsuleStyle.intOf(raw['bgColor'], 0),
            CastCapsuleStyle.intOf(raw['bgColorNight'], 0),
            CastCapsuleStyle.stringOf(raw['bgImage'], ''),
            CastCapsuleStyle.stringOf(raw['bgImageNight'], ''),
            CastCapsuleStyle.intOf(raw['avatarRadius'], 100),
            CastCapsuleStyle.intOf(raw['avatarScale'], 100),
            CastCapsuleStyle.intOf(raw['avatarDx'], 0),
            CastCapsuleStyle.intOf(raw['avatarDy'], 0),
            CastCapsuleStyle.boolOf(raw['showAvatar'], true),
            CastCapsuleStyle.boolOf(raw['showName'], true),
            CastCapsuleStyle.boolOf(raw['showPool'], true),
        );
    }

    private static intOf(value: Object | null | undefined, fallback: number): number {
        if (value === undefined || value === null) {
            return fallback;
        }
        const parsed: number = Number(value);
        return Number.isFinite(parsed) ? Math.round(parsed) : fallback;
    }

    private static boolOf(value: Object | null | undefined, fallback: boolean): boolean {
        if (value === undefined || value === null) {
            return fallback;
        }
        return String(value) === 'true';
    }

    private static stringOf(value: Object | null | undefined, fallback: string): string {
        if (value === undefined || value === null) {
            return fallback;
        }
        return typeof value === 'string' ? value as string : fallback;
    }

    /** 上游 companion val Default = CastCapsuleStyle()：跟「从没设过」完全一致的那一份。 */
    static readonly Default: CastCapsuleStyle = new CastCapsuleStyle();

    /** 上游 fun safe(style: CastCapsuleStyle?): CastCapsuleStyle = style ?: Default */
    static safe(style: CastCapsuleStyle | null): CastCapsuleStyle {
        return style === null ? CastCapsuleStyle.Default : style;
    }
}
