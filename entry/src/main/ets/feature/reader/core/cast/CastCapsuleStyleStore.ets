/**
 * 朗读胶囊样式的读写出口（数据面 1:1）。
 * 上游：app/src/main/java/io/legado/app/help/readaloud/cast/CastCapsuleStyleStore.kt
 *
 * 结构映射（语言/平台差异，不是语义差异）：
 *   object CastCapsuleStyleStore                                  → 静态成员类（本仓既有做法，同 CastSyntaxStore）
 *   ROLE / PLACEHOLDER / BGM / TYPES                              → static readonly 常量与常量数组
 *   private const val PREFS = "cast_prefs"                        → static readonly PREFS（与 CastSyntaxStore 同一个 prefs 文件）
 *   @Volatile private var snapshot / cachedNight / cachedNightKey → 静态字段（ArkTS 单 UI 线程，且本文件无 await 窗口）
 *   @Volatile var signature: Int = 0  private set                 → private static signatureValue + static get signature
 *   prefs(): SharedPreferences（Koin 取全局 Context）              → 组合根 install(context) 注入 + @kit.ArkData preferences
 *   private fun CastCapsuleStyle.resolved(night)                  → private static resolved(style, night)
 *   suspend fun preload / saveImage / deleteImage / CastCapsuleImageCache
 *                                                                 → 已转（卡 B：本文件末尾三个方法 + CastCapsuleImageCache.ets）
 *
 * 路径差异（登记在 README）：上游把本类放在 help/readaloud/cast/，本仓放 feature/reader/core/cast/，
 *   与同域已落地的 CastSyntaxStore.ets 同目录（本仓既有分层先例，import 路径因此少一级反转）。
 *
 * 已知差异（C 类，平台替身）：
 *   1) set() 返回 Promise：上游 putString(...).apply() 是同步提交、异步落盘；本端 preferences 的 put/flush 是异步 API，
 *      只能用 async 表达同一序列（与 CastSyntaxStore.save 同口径）。
 *   2) 未 install Context 时 set() 抛错（上游 appCtx 恒存在，走不到该状态）；读取侧不抛，按默认样式工作。
 *   3) resetCache() 是本端新增的测试/重装配入口（上游没有），同时清空 signature 计数。
 *   4) 底图（卡 B）：saveImage 用 fs 同步 IO + "file://" + 绝对路径（上游 Uri.fromFile().toString() 同形）；
 *      deleteImage 用「字符串父目录比较 + 显式拒绝 .. 段」代替 File.canonicalFile 的规范化；
 *      preload 上游 suspend → async（内部 await CastCapsuleImageCache.load）。
 *
 * signature 语义（照抄上游）：每次写样式 +1，分页缓存把它算进章节身份——头像位移会改胶囊宽度，
 *   身份不变旧页会一直挂着量好的宽度。计数器只活在进程内（不落盘），进程启动为 0。
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { Logger } from '../../../../utils/AppLog';
import { FileUtils } from '../../../../utils/FileUtils';
import { CastCapsuleStyle } from './CastCapsuleStyle';
import { CastCapsuleImageCache } from './CastCapsuleImageCache';
import { ReadSessionState } from '../../../../model/ReadSessionState';

/**
 * 三类胶囊各存一份样式：角色胶囊、未分配占位胶囊、配乐胶囊。
 * 存法是一条 JSON / 一个键，跟背景音乐池那几个开关同一个 prefs 文件（cast_prefs），不占数据库版本。
 */
export class CastCapsuleStyleStore {
    /** 上游 prefs 文件名（与 CastSyntaxStore 共用同一个文件）。 */
    static readonly PREFS: string = 'cast_prefs';
    /** 上游 const val ROLE / PLACEHOLDER / BGM。 */
    static readonly ROLE: string = 'role';
    static readonly PLACEHOLDER: string = 'placeholder';
    static readonly BGM: string = 'bgm';
    /** 上游 val TYPES = listOf(ROLE, PLACEHOLDER, BGM)：设置页的类型切换顺序。 */
    static readonly TYPES: string[] = ['role', 'placeholder', 'bgm'];

    /** 上游 @Volatile private var snapshot: Map<String, CastCapsuleStyle> */
    private static snapshot: Map<string, CastCapsuleStyle> = new Map<string, CastCapsuleStyle>();
    /** 上游 @Volatile private var cachedNight / cachedNightKey：一帧里反复取同一类型不重复算。 */
    private static cachedNight: Map<string, CastCapsuleStyle> = new Map<string, CastCapsuleStyle>();
    private static cachedNightKey: number = -1;
    /** 上游 @Volatile var signature: Int = 0 (private set) */
    private static signatureValue: number = 0;

    /** 本端新增：组合根注入的 Context 与其 preferences 句柄（上游由 Koin 每次现取）。 */
    private static injectedContext: common.Context | null = null;
    private static prefsCache: preferences.Preferences | null = null;

    /** 上游 signature（只读）：每次写样式 +1，CastRenderOptions.signatureFor 据它判定要不要重排。 */
    static get signature(): number {
        return CastCapsuleStyleStore.signatureValue;
    }

    /** 组合根注入 Context（等价上游 Koin 里的全局 android Context）。可重复调用，切换 Context 会重取 prefs。 */
    static install(context: common.Context): void {
        CastCapsuleStyleStore.injectedContext = context;
        CastCapsuleStyleStore.prefsCache = null;
    }

    /** 测试/重装配用：清空进程内缓存与计数（上游没有，与 AppConfigStore.reset / CastSyntaxStore.resetCache 同约定）。 */
    static resetCache(): void {
        CastCapsuleStyleStore.snapshot = new Map<string, CastCapsuleStyle>();
        CastCapsuleStyleStore.cachedNight = new Map<string, CastCapsuleStyle>();
        CastCapsuleStyleStore.cachedNightKey = -1;
        CastCapsuleStyleStore.signatureValue = 0;
    }

    private static prefs(): preferences.Preferences | null {
        const cached: preferences.Preferences | null = CastCapsuleStyleStore.prefsCache;
        if (cached !== null) {
            return cached;
        }
        const context: common.Context | null = CastCapsuleStyleStore.injectedContext;
        if (context === null) {
            return null;
        }
        try {
            const options: preferences.Options = { name: CastCapsuleStyleStore.PREFS };
            const pref: preferences.Preferences = preferences.getPreferencesSync(context, options);
            CastCapsuleStyleStore.prefsCache = pref;
            return pref;
        } catch (error) {
            Logger.warn('CastCapsuleStyleStore: open prefs failed: ' + (error as Error).message);
            return null;
        }
    }

    /** 上游 private fun key(type) = "capsuleStyle_${type}" */
    private static keyOf(type: string): string {
        return 'capsuleStyle_' + type;
    }

    /**
     * 上游 raw(type)：原始样式（深浅两套都在里面）。
     *   snapshot[type] ?: runCatching { 读键 → GSON.fromJson }.getOrNull()?.also { snapshot += } ?: Default
     * 解析失败 / 键不存在时**不写快照**（上游的 also 只在成功分支），下次调用会重读盘。
     */
    static raw(type: string): CastCapsuleStyle {
        const cached: CastCapsuleStyle | undefined = CastCapsuleStyleStore.snapshot.get(type);
        if (cached !== undefined) {
            return cached;
        }
        const pref: preferences.Preferences | null = CastCapsuleStyleStore.prefs();
        if (pref === null) {
            return CastCapsuleStyle.Default;
        }
        const text: preferences.ValueType = pref.getSync(CastCapsuleStyleStore.keyOf(type), '');
        const parsed: CastCapsuleStyle | null = typeof text === 'string'
            ? CastCapsuleStyle.fromJson(text as string)
            : null;
        if (parsed === null) {
            return CastCapsuleStyle.Default;
        }
        CastCapsuleStyleStore.snapshot.set(type, parsed);
        return parsed;
    }

    /**
     * 上游 current(type)：按当前深浅模式取好色与图的那一份；一帧里反复调用同一类型不会重复算。
     * 夜间判定取上游 ReadStyleResolver.isNightTheme() = ReadSessionState.isDarkThemeOverride ?: isNightThemeCompat，
     * 本仓这一条由 model/ReadSessionState.ets 的 isNightTheme() 承接（ReadBookConfig.isNightTheme() 只是转发）。
     */
    static current(type: string): CastCapsuleStyle {
        const night: boolean = ReadSessionState.isNightTheme();
        const key: number = (CastCapsuleStyleStore.signatureValue << 1) | (night ? 1 : 0);
        if (key === CastCapsuleStyleStore.cachedNightKey) {
            const hit: CastCapsuleStyle | undefined = CastCapsuleStyleStore.cachedNight.get(type);
            if (hit !== undefined) {
                return hit;
            }
            return CastCapsuleStyleStore.resolved(CastCapsuleStyleStore.raw(type), night);
        }
        const resolved: Map<string, CastCapsuleStyle> = new Map<string, CastCapsuleStyle>();
        for (const each of CastCapsuleStyleStore.TYPES) {
            resolved.set(each, CastCapsuleStyleStore.resolved(CastCapsuleStyleStore.raw(each), night));
        }
        CastCapsuleStyleStore.cachedNight = resolved;
        CastCapsuleStyleStore.cachedNightKey = key;
        const found: CastCapsuleStyle | undefined = resolved.get(type);
        return found !== undefined ? found : CastCapsuleStyle.Default;
    }

    /**
     * 上游 set(type, style)：换快照、失效夜间缓存、落盘、signature++（顺序照抄）。
     * 异步差异与未注入即报错的差异见文件头 C 类偏差；抛错发生在任何状态变更之前，不会留下半写。
     */
    static async set(type: string, style: CastCapsuleStyle): Promise<void> {
        const pref: preferences.Preferences | null = CastCapsuleStyleStore.prefs();
        if (pref === null) {
            throw new Error('CastCapsuleStyleStore 未注入 Context：组合根需先调用 CastCapsuleStyleStore.install(context)');
        }
        CastCapsuleStyleStore.snapshot.set(type, style);
        CastCapsuleStyleStore.cachedNightKey = -1;
        await pref.put(CastCapsuleStyleStore.keyOf(type), style.toJson());
        await pref.flush();
        CastCapsuleStyleStore.signatureValue++;
    }

    /**
     * 上游 reset(type) = set(type, CastCapsuleStyle.Default)。
     * 本端取 new CastCapsuleStyle()：与 Default 同值，但字段可变，避免把共享默认实例放进快照后被就地改坏。
     */
    static async reset(type: string): Promise<void> {
        await CastCapsuleStyleStore.set(type, new CastCapsuleStyle());
    }

    /**
     * 上游 private fun CastCapsuleStyle.resolved(night) = copy(
     *   bgColor = backgroundColor(night), bgImage = backgroundImage(night),
     *   bgColorNight = 0, bgImageNight = "" )：把「当前模式该用哪一套」折叠成一份可直接绘制的样式。
     */
    private static resolved(style: CastCapsuleStyle, night: boolean): CastCapsuleStyle {
        const copy: CastCapsuleStyle = style.clone();
        copy.bgColor = style.backgroundColor(night);
        copy.bgImage = style.backgroundImage(night);
        copy.bgColorNight = 0;
        copy.bgImageNight = '';
        return copy;
    }

    // ---------- 底图（卡 B，上游 CastCapsuleStyleStore.kt:92-117） ----------

    /** 上游 IMAGE_DIR = "cast_capsule_images"（Store.kt:35）：底图落盘目录（相对 filesDir）。 */
    static readonly IMAGE_DIR: string = 'cast_capsule_images';

    /**
     * 上游 fun saveImage(context: Context, source: Uri): String（Store.kt:95-103）：
     * 把选中的图片复制进应用目录（content URI 的授权会过期，落盘后才管长期显示），返回 file:// 地址。
     * 参数差异：上游的 Context 由本端 install(context) 注入（同 prefs 口径）；source 取 picker 给的 URI 串。
     * 无体积校验：上游也没有——空文件也会被复制并返回地址。
     */
    static saveImage(sourceUri: string): string {
        const context: common.Context | null = CastCapsuleStyleStore.injectedContext;
        if (context === null) {
            throw new Error('CastCapsuleStyleStore 未注入 Context：组合根需先调用 CastCapsuleStyleStore.install(context)');
        }
        const dir: string = context.filesDir + '/' + CastCapsuleStyleStore.IMAGE_DIR;
        if (!fs.accessSync(dir)) {
            fs.mkdirSync(dir, true);
        }
        const target: string = dir + '/capsule_' + Date.now().toString() + '.img';
        const source = fs.openSync(sourceUri, fs.OpenMode.READ_ONLY);
        try {
            const stat = fs.statSync(source.fd);
            const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
            const read: number = stat.size > 0 ? fs.readSync(source.fd, buffer) : 0;
            const destination = fs.openSync(target, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
            try {
                if (read > 0) {
                    fs.writeSync(destination.fd, buffer.slice(0, read));
                }
            } finally {
                fs.closeSync(destination);
            }
        } finally {
            fs.closeSync(source);
        }
        return FileUtils.fileUrl(target);
    }

    /**
     * 上游 fun deleteImage(uri: String)（Store.kt:106-112）：换图或清除时把旧文件删掉，只删自己那个目录里的。
     * 上游靠 File.canonicalFile 做规范化（抵消 .. 与符号链接），本端没有 canonicalFile，改为「显式拒绝 .. 段 +
     * 父目录字符串相等 + 存在才删」，可证范围与失效范围见 case README 的 C 类替身条目。
     */
    static deleteImage(uri: string): void {
        if (uri.trim().length === 0) {
            return;
        }
        const context: common.Context | null = CastCapsuleStyleStore.injectedContext;
        if (context === null) {
            return;
        }
        const imageDir: string = context.filesDir + '/' + CastCapsuleStyleStore.IMAGE_DIR;
        const path: string = uri.startsWith('file://') ? uri.substring('file://'.length) : uri;
        if (path.length === 0 || path.indexOf('/../') >= 0 || path.indexOf('/..') === path.length - 3) {
            return;
        }
        const slash: number = path.lastIndexOf('/');
        if (slash <= 0) {
            return;
        }
        if (path.substring(0, slash) !== imageDir) {
            return;
        }
        if (!fs.accessSync(path)) {
            return;
        }
        fs.unlinkSync(path);
    }

    /** 上游 suspend fun preload(style: CastCapsuleStyle)（Store.kt:114-116）：bgImage 非空才预热解码。 */
    static async preload(style: CastCapsuleStyle): Promise<void> {
        if (style.bgImage.length > 0) {
            await CastCapsuleImageCache.load(style.bgImage);
        }
    }
}
