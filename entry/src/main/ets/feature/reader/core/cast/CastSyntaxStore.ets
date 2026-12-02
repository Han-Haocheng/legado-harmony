// 多角色标记语法 Store（数据面 1:1）。
// 上游：app/src/main/java/io/legado/app/help/readaloud/cast/CastSyntaxStore.kt（105 行）
//      + feature/reader/core/cast/CastSyntax.kt（108 行，已由 ./CastMarkers.ets 1:1 落地，本文件直接复用，不复制）
//
// 结构映射（Kotlin → ArkTS，均为语言/平台构造差异，不是语义差异）：
//   object CastSyntaxStore                        → 静态成员类 CastSyntaxStore
//   data class Config（4 字段 + 默认值）           → 顶层 export class Config（字段名/顺序/默认值逐字对齐）
//   enum class ValidationError { NONE, … }        → export enum ValidationError（枚举值/顺序逐字对齐）
//   @Volatile private var cached: CastSyntax?     → 静态 cached + 静态 prefsCache
//   synchronized(this) { … }                      → 不加锁：ArkTS 单 UI 线程，且本方法同步、无 await（无重入窗口）
//   prefs(): SharedPreferences（Koin 取全局 Context）→ 组合根 install(context) 注入 + preferences 模块
//
// 存储后端选型（不新造后端，但保留上游的文件分层）：
//   上游把这 4 个键放在**独立的** SharedPreferences 文件 "cast_prefs"（不是 DataStore / AppConfigStore）。
//   本端照抄该分层：仍用 @kit.ArkData 的 preferences（与 AppConfigStoreDaoImpl 同一后端），文件名单仍为 "cast_prefs"、
//   键名仍为 castMarkStart / castMarkEnd / castPoolStart / castPoolEnd。理由：
//     1) 上游刻意不放 DataStore：本 Store 是阅读器热路径的符号配置，值是**原始字符串**；
//        AppConfigStore 会给值加 's:'/'n:' 类型前缀（data/AppConfigStoreDaoImpl.ets:40-46），
//        放进去就不是同一份盘上形态，golden 的 prefsCount/键值读数都会变；
//     2) AppConfigStore 未 init 时 requireCore() 抛错，而朗读链路不允许依赖设置系统的启动顺序；
//        preferences 同步读取（getSync）可随时用，与上游 getSharedPreferences 的可用性一致；
//     3) 4 个键在上游没有 PreferKey/ReadAloudSettings 对应项，塞进设置库会造出上游不存在的设置面。
//   注入方式：上游靠 Koin 拿全局 Context；本端没有 DI 容器，改由组合根调用 CastSyntaxStore.install(context)。
//   未注入时按默认符号工作（CastSyntax.kt 头注释的同一口径：holder 默认值保证纯计算链路永远可用）。
//
// 已知差异（C 类，平台替身）：save() 返回 Promise —— 上游 save 是同步的（edit().apply()）；
//   本端 preferences 的写入/落盘是异步 API（put/flush 返回 Promise），只能用 async 表达同一序列。
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Logger } from '../../../../utils/AppLog';
import {
    CastSyntax,
    CastSyntaxHolder,
    DEFAULT_MARK_START,
    DEFAULT_MARK_END,
    DEFAULT_POOL_START,
    DEFAULT_POOL_END,
} from './CastMarkers';

/**
 * 校验失败的原因，UI 据此提示。上游 CastSyntaxStore.kt:28 的
 * enum class ValidationError { NONE, EMPTY, TOO_LONG, DUPLICATED }。
 */
export enum ValidationError {
    NONE,
    EMPTY,
    TOO_LONG,
    DUPLICATED,
}

/**
 * 页面展示用的四个符号（上游 data class Config，
 * 默认值依次取 CastSyntax 的 DEFAULT_MARK_START/MARK_END/POOL_START/POOL_END）。
 */
export class Config {
    markStart: string = DEFAULT_MARK_START;
    markEnd: string = DEFAULT_MARK_END;
    poolStart: string = DEFAULT_POOL_START;
    poolEnd: string = DEFAULT_POOL_END;

    constructor(
        markStart: string = DEFAULT_MARK_START,
        markEnd: string = DEFAULT_MARK_END,
        poolStart: string = DEFAULT_POOL_START,
        poolEnd: string = DEFAULT_POOL_END,
    ) {
        this.markStart = markStart;
        this.markEnd = markEnd;
        this.poolStart = poolStart;
        this.poolEnd = poolEnd;
    }

    /** 上游 data class 的 copy()（本端既有实体的同名约定）。 */
    clone(): Config {
        return new Config(this.markStart, this.markEnd, this.poolStart, this.poolEnd);
    }
}

/**
 * 「多角色识别」符号配置：读写 prefs 并把生效语法推给 CastSyntaxHolder。
 * 阅读器测量/注入链路是热路径（每段都要跑正则），所以带内存缓存：
 * current 只在首次或 save 之后重读 prefs 并重建 CastSyntax。UI/ViewModel 一律经本类，不直接碰 preferences。
 */
export class CastSyntaxStore {
    /** 上游 :18 prefs 文件名（上游是独立的 SharedPreferences 文件，不是 DataStore）。 */
    static readonly PREFS: string = 'cast_prefs';
    /** 上游 :19-22 的四个键名。 */
    static readonly KEY_MARK_START: string = 'castMarkStart';
    static readonly KEY_MARK_END: string = 'castMarkEnd';
    static readonly KEY_POOL_START: string = 'castPoolStart';
    static readonly KEY_POOL_END: string = 'castPoolEnd';

    /** 单个符号的最长字符数；再长只会让标记吃掉正文。上游 :25 const val MAX_SYMBOL_CHARS = 4。 */
    static readonly MAX_SYMBOL_CHARS: number = 4;

    /** 上游 @Volatile private var cached: CastSyntax? */
    private static cached: CastSyntax | null = null;
    /** 本端新增：组合根注入的 Context 与其 preferences 句柄（上游由 Koin 每次现取）。 */
    private static injectedContext: common.Context | null = null;
    private static prefsCache: preferences.Preferences | null = null;

    /** 组合根注入 Context（等价上游 Koin 里的全局 android Context）。可重复调用，切换 Context 会重取 prefs。 */
    static install(context: common.Context): void {
        CastSyntaxStore.injectedContext = context;
        CastSyntaxStore.prefsCache = null;
    }

    /** 测试/重装配用：清空进程内缓存（上游没有，仅测试便利，与 AppConfigStore.reset 同约定）。 */
    static resetCache(): void {
        CastSyntaxStore.cached = null;
        CastSyntaxStore.prefsCache = null;
    }

    private static prefs(): preferences.Preferences | null {
        const cached: preferences.Preferences | null = CastSyntaxStore.prefsCache;
        if (cached !== null) {
            return cached;
        }
        const context: common.Context | null = CastSyntaxStore.injectedContext;
        if (context === null) {
            return null;
        }
        try {
            const options: preferences.Options = { name: CastSyntaxStore.PREFS };
            const pref: preferences.Preferences = preferences.getPreferencesSync(context, options);
            CastSyntaxStore.prefsCache = pref;
            return pref;
        } catch (error) {
            Logger.warn('CastSyntaxStore: open prefs failed: ' + (error as Error).message);
            return null;
        }
    }

    /** 上游 p.getString(key, default) ?: default：非字符串一律回落到默认值。 */
    private static readOr(pref: preferences.Preferences, key: string, defaultValue: string): string {
        const value: preferences.ValueType = pref.getSync(key, defaultValue);
        return typeof value === 'string' ? (value as string) : defaultValue;
    }

    /**
     * 上游 current()：装载并推送当前语法；已缓存时零成本。所有读取标记的入口先调它。
     * 未 install Context 时用默认符号（并把默认推给 holder），不抛错——朗读链路不能因配置缺失而断。
     */
    static current(): CastSyntax {
        const cached: CastSyntax | null = CastSyntaxStore.cached;
        if (cached !== null) {
            return cached;
        }
        const pref: preferences.Preferences | null = CastSyntaxStore.prefs();
        let syntax: CastSyntax;
        if (pref === null) {
            syntax = new CastSyntax();
        } else {
            syntax = new CastSyntax(
                CastSyntaxStore.readOr(pref, CastSyntaxStore.KEY_MARK_START, DEFAULT_MARK_START),
                CastSyntaxStore.readOr(pref, CastSyntaxStore.KEY_MARK_END, DEFAULT_MARK_END),
                CastSyntaxStore.readOr(pref, CastSyntaxStore.KEY_POOL_START, DEFAULT_POOL_START),
                CastSyntaxStore.readOr(pref, CastSyntaxStore.KEY_POOL_END, DEFAULT_POOL_END),
            );
        }
        CastSyntaxStore.cached = syntax;
        CastSyntaxHolder.current = syntax;
        return syntax;
    }

    /** 页面展示用的当前配置。上游 fun config(): Config = current().let { Config(...) } */
    static config(): Config {
        const it: CastSyntax = CastSyntaxStore.current();
        return new Config(it.markStart, it.markEnd, it.poolStart, it.poolEnd);
    }

    /** 预览：按给定符号生成一个示例标记（不落库）。上游 :71-75。 */
    static preview(config: Config): string {
        const marker: string | null = new CastSyntax(
            config.markStart, config.markEnd, config.poolStart, config.poolEnd)
            .markerText('张三', '男青年');
        return marker === null ? '' : marker;
    }

    /**
     * 上游 validate()：空 → EMPTY；超长 → TOO_LONG；池分隔与包裹符号相同或四值有重复 → DUPLICATED。
     * 顺序逐条照抄（先判空，再判长，再判重复）。isBlank 用 trim() 近似 Kotlin Char.isWhitespace 口径。
     */
    static validate(config: Config): ValidationError {
        const values: string[] =
            [config.markStart, config.markEnd, config.poolStart, config.poolEnd];
        for (const value of values) {
            if (value.trim().length === 0) {
                return ValidationError.EMPTY;
            }
        }
        for (const value of values) {
            if (value.length > CastSyntaxStore.MAX_SYMBOL_CHARS) {
                return ValidationError.TOO_LONG;
            }
        }
        // 池分隔不能与包裹符号相同：'>>' 作分隔会让 markerRegex 的第二分支先吃掉收尾符号
        if (config.poolStart === config.markStart || config.poolStart === config.markEnd
            || config.poolEnd === config.markStart || config.poolEnd === config.markEnd) {
            return ValidationError.DUPLICATED;
        }
        const distinct: string[] = [];
        for (const value of values) {
            if (distinct.indexOf(value) < 0) {
                distinct.push(value);
            }
        }
        if (distinct.length < values.length) {
            return ValidationError.DUPLICATED;
        }
        return ValidationError.NONE;
    }

    /**
     * 上游 save()：校验通过才落库并让缓存失效；非法返回错误码且**不写盘**。
     * 异步差异见文件头（preferences 的 put/flush 是 Promise）。
     */
    static async save(config: Config): Promise<ValidationError> {
        const error: ValidationError = CastSyntaxStore.validate(config);
        if (error !== ValidationError.NONE) {
            return error;
        }
        const pref: preferences.Preferences | null = CastSyntaxStore.prefs();
        if (pref === null) {
            throw new Error('CastSyntaxStore 未注入 Context：组合根需先调用 CastSyntaxStore.install(context)');
        }
        await pref.put(CastSyntaxStore.KEY_MARK_START, config.markStart);
        await pref.put(CastSyntaxStore.KEY_MARK_END, config.markEnd);
        await pref.put(CastSyntaxStore.KEY_POOL_START, config.poolStart);
        await pref.put(CastSyntaxStore.KEY_POOL_END, config.poolEnd);
        await pref.flush();
        CastSyntaxStore.cached = null;
        CastSyntaxStore.current();
        return ValidationError.NONE;
    }

    /**
     * 重置为默认符号。上游 CastSyntaxStore 没有 reset：ViewModel 的 Reset 动作就是
     * save(Config()) 的默认值（MultiRoleRecognitionViewModel.kt:12-27），这里显式给出同名入口。
     */
    static async reset(): Promise<ValidationError> {
        return CastSyntaxStore.save(new Config());
    }
}
