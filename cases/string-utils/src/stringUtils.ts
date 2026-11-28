// StringUtils.kt 的 1:1 转写：io.legado.app.utils.StringUtils（Kotlin `object` → 静态成员类）
// 上游：app/src/main/java/io/legado/app/utils/StringUtils.kt（388 行，harmony/ohos7 基线）
//
// 1:1 项：类名/函数名/参数名、分支顺序、运算符结合序、正则字面量、Int 32 位溢出与整数除法语义。
// 平台能力（不属于逐行，见文件末尾「平台能力」段，replay/ark 侧注入）：
//   - android.text.TextUtils.isEmpty → isTextEmpty
//   - android.util.Base64（NO_WRAP）→ base64Encode/base64Decode（纯 TS，无平台依赖）
//   - java.text.SimpleDateFormat / java.util.Calendar / java.time.LocalDate → SimpleDateFormat / CalendarInstance
//   - java.util.zip.GZIPOutputStream / GZIPInputStream → 由 GzipProvider 能力注入
//
// 注意：compress 在上游「未 finish gzip 就取 ByteArrayOutputStream」是有意照抄的上游行为
// （见 s13 场景：base64 只含 10 字节头，往返必然失败），不是本转写引入的 bug。

export const HOUR_OF_DAY: number = 24;
export const DAY_OF_YESTERDAY: number = 2;
export const TIME_UNIT: number = 60;

const SINGLE_CHINESE_DIGIT: RegExp = new RegExp("^[〇零一二三四五六七八九壹贰叁肆伍陆柒捌玖]$");
const NUMBER_REGEX: RegExp = new RegExp("[0-9]+");
// Kotlin Regex.matches(str) = 整串匹配；"-?[0-9]+" 直接锚定等价
const NUMERIC_REGEX: RegExp = new RegExp("^-?[0-9]+$");
// Kotlin：Regex("\\\\u(\\p{XDigit}{4})")，即「反斜杠 + u + 4 位十六进制」；\\p{XDigit} 为 ASCII [0-9a-fA-F]
const UNICODE_REGEX: RegExp = new RegExp("\\\\u([0-9a-fA-F]{4})", "g");
// Kotlin："\\\\s+".toRegex() 的 \\s 是 ASCII 空白集（Java 默认不开 UNICODE_CHARACTER_CLASS），显式展开（PIPELINE 硬性规则 6）
const WHITESPACE_RUN: RegExp = new RegExp("[ \\t\\n\\u000B\\f\\r]+", "g");

const CHN_MAP: Map<string, number> = chnMap();

function chnMap(): Map<string, number> {
    const map: Map<string, number> = new Map<string, number>();
    let cnStr: string = "零一二三四五六七八九十";
    for (let i = 0; i <= 10; i++) {
        map.set(cnStr.substring(i, i + 1), i);
    }
    cnStr = "〇壹贰叁肆伍陆柒捌玖拾";
    for (let i = 0; i <= 10; i++) {
        map.set(cnStr.substring(i, i + 1), i);
    }
    map.set("两", 2);
    map.set("百", 100);
    map.set("佰", 100);
    map.set("千", 1000);
    map.set("仟", 1000);
    map.set("万", 10000);
    map.set("亿", 100000000);
    return map;
}

// Kotlin：ChnMap[ch]!! —— 缺键抛 NPE，被 runCatching 吞成 -1
function requireChnValue(ch: string): number {
    const value: number | undefined = CHN_MAP.get(ch);
    if (value === undefined) {
        throw new Error("NullPointerException: ChnMap[" + ch + "]");
    }
    return value;
}

// Integer.parseInt(s) / Integer.parseInt(s, radix)
export function parseIntStrict(text: string, radix: number): number {
    const digits: string = radix === 16 ? "[0-9a-fA-F]+" : "[0-9]+";
    const pattern: RegExp = new RegExp("^[+-]?" + digits + "$");
    if (!pattern.test(text)) {
        throw new Error("NumberFormatException: " + text);
    }
    const negative: boolean = text.substring(0, 1) === "-";
    const body: string = text.replace(new RegExp("^[+-]"), "");
    const magnitude: number = radix === 16 ? hexToNumber(body) : Number(body);
    const signed: number = negative ? -magnitude : magnitude;
    if (signed > 2147483647 || signed < -2147483648) {
        throw new Error("NumberFormatException: out of int range");
    }
    return signed | 0;
}

function hexToNumber(body: string): number {
    let value: number = 0;
    for (let i = 0; i < body.length; i++) {
        value = value * 16 + hexDigit(body.charCodeAt(i));
    }
    return value;
}

function hexDigit(code: number): number {
    if (code >= 48 && code <= 57) {
        return code - 48;
    }
    if (code >= 97 && code <= 102) {
        return code - 87;
    }
    return code - 55;
}

// ---- Result<String>（Kotlin kotlin.Result 的最小 1:1 对应）----
export class StringResult {
    private readonly okFlag: boolean;
    private readonly valueText: string;
    private readonly errorText: string;

    private constructor(okFlag: boolean, valueText: string, errorText: string) {
        this.okFlag = okFlag;
        this.valueText = valueText;
        this.errorText = errorText;
    }

    static success(valueText: string): StringResult {
        return new StringResult(true, valueText, "");
    }

    static failure(errorText: string): StringResult {
        return new StringResult(false, "", errorText);
    }

    isSuccess(): boolean {
        return this.okFlag;
    }

    isFailure(): boolean {
        return !this.okFlag;
    }

    getOrThrow(): string {
        if (!this.okFlag) {
            throw new Error(this.errorText);
        }
        return this.valueText;
    }

    getOrDefault(fallback: string): string {
        return this.okFlag ? this.valueText : fallback;
    }

    map(transform: (value: string) => string): StringResult {
        if (!this.okFlag) {
            return this;
        }
        return StringResult.success(transform(this.valueText));
    }

    fold(onSuccess: (value: string) => string, onFailure: (error: string) => string): string {
        return this.okFlag ? onSuccess(this.valueText) : onFailure(this.errorText);
    }

    toString(): string {
        return this.okFlag ? "Success(" + this.valueText + ")" : "Failure(" + this.errorText + ")";
    }
}

// ---- 平台能力：GZIP 流 ----
export interface GzipWriterHandle {
    write(bytes: Uint8Array): void;

    close(): void;
}

export interface GzipReaderHandle {
    copyTo(sink: ByteSink): void;

    close(): void;
}

export interface GzipProvider {
    // 对应 java.util.zip.GZIPOutputStream(out)：构造即写 10 字节头，finish 之后才落 trailer
    openWriter(sink: ByteSink): GzipWriterHandle;

    // 对应 java.util.zip.GZIPInputStream(input)
    openReader(input: ByteArrayInputStream): GzipReaderHandle;
}

let gzipProvider: GzipProvider | null = null;

export function setGzipProvider(provider: GzipProvider): void {
    gzipProvider = provider;
}

function requireGzipProvider(): GzipProvider {
    if (gzipProvider === null) {
        throw new Error("StringUtils: GZIP provider 未注入（平台能力）");
    }
    return gzipProvider;
}

// java.io.ByteArrayOutputStream
export class ByteSink {
    private chunks: Uint8Array[] = [];
    private closed: boolean = false;

    write(bytes: Uint8Array): void {
        this.chunks.push(bytes);
    }

    toByteArray(): Uint8Array {
        let total: number = 0;
        for (const chunk of this.chunks) {
            total += chunk.length;
        }
        const out: Uint8Array = new Uint8Array(total);
        let offset: number = 0;
        for (const chunk of this.chunks) {
            out.set(chunk, offset);
            offset += chunk.length;
        }
        return out;
    }

    toStringUtf8(): string {
        return utf8Decode(this.toByteArray());
    }

    close(): void {
        this.closed = true;
        this.chunks = [];
    }

    isClosed(): boolean {
        return this.closed;
    }
}

// java.io.ByteArrayInputStream
export class ByteArrayInputStream {
    private readonly content: Uint8Array;

    constructor(content: Uint8Array) {
        this.content = content;
    }

    getBytes(): Uint8Array {
        return this.content;
    }
}

// ---- android.util.Base64 的 NO_WRAP 等价实现（纯 TS，无 Buffer）----
const BASE64_ALPHABET: string = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

export function base64Encode(bytes: Uint8Array): string {
    let out: string = "";
    let i: number = 0;
    while (i + 2 < bytes.length) {
        const triple: number = (bytes[i] << 16) | (bytes[i + 1] << 8) | bytes[i + 2];
        out += BASE64_ALPHABET.charAt((triple >> 18) & 0x3f);
        out += BASE64_ALPHABET.charAt((triple >> 12) & 0x3f);
        out += BASE64_ALPHABET.charAt((triple >> 6) & 0x3f);
        out += BASE64_ALPHABET.charAt(triple & 0x3f);
        i += 3;
    }
    const rest: number = bytes.length - i;
    if (rest === 1) {
        const single: number = bytes[i] << 16;
        out += BASE64_ALPHABET.charAt((single >> 18) & 0x3f);
        out += BASE64_ALPHABET.charAt((single >> 12) & 0x3f);
        out += "==";
    } else if (rest === 2) {
        const pair: number = (bytes[i] << 16) | (bytes[i + 1] << 8);
        out += BASE64_ALPHABET.charAt((pair >> 18) & 0x3f);
        out += BASE64_ALPHABET.charAt((pair >> 12) & 0x3f);
        out += BASE64_ALPHABET.charAt((pair >> 6) & 0x3f);
        out += "=";
    }
    return out;
}

export function base64Decode(text: string): Uint8Array {
    const clean: string = text.replace(new RegExp("[\\r\\n]", "g"), "");
    if (clean.length % 4 !== 0) {
        throw new Error("IllegalArgumentException: base64 长度不是 4 的倍数");
    }
    const bytes: number[] = [];
    let i: number = 0;
    while (i < clean.length) {
        const c0: number = base64Value(clean.charAt(i));
        const c1: number = base64Value(clean.charAt(i + 1));
        const c2raw: string = clean.charAt(i + 2);
        const c3raw: string = clean.charAt(i + 3);
        const c2: number = c2raw === "=" ? 0 : base64Value(c2raw);
        const c3: number = c3raw === "=" ? 0 : base64Value(c3raw);
        const triple: number = (c0 << 18) | (c1 << 12) | (c2 << 6) | c3;
        bytes.push((triple >> 16) & 0xff);
        if (c2raw !== "=") {
            bytes.push((triple >> 8) & 0xff);
        }
        if (c3raw !== "=") {
            bytes.push(triple & 0xff);
        }
        i += 4;
    }
    const out: Uint8Array = new Uint8Array(bytes.length);
    for (let k: number = 0; k < bytes.length; k++) {
        out[k] = bytes[k];
    }
    return out;
}

function base64Value(ch: string): number {
    const index: number = BASE64_ALPHABET.indexOf(ch);
    if (index < 0) {
        throw new Error("IllegalArgumentException: 非法 base64 字符 " + ch);
    }
    return index;
}

// ---- UTF-8（String.toByteArray() / ByteArray.toString() 默认 UTF-8）----
export function utf8Encode(text: string): Uint8Array {
    const bytes: number[] = [];
    for (let i: number = 0; i < text.length; i++) {
        let codePoint: number = text.charCodeAt(i);
        if (codePoint >= 0xd800 && codePoint <= 0xdbff && i + 1 < text.length) {
            const low: number = text.charCodeAt(i + 1);
            if (low >= 0xdc00 && low <= 0xdfff) {
                codePoint = 0x10000 + ((codePoint - 0xd800) << 10) + (low - 0xdc00);
                i++;
            }
        }
        if (codePoint < 0x80) {
            bytes.push(codePoint);
        } else if (codePoint < 0x800) {
            bytes.push(0xc0 | (codePoint >> 6));
            bytes.push(0x80 | (codePoint & 0x3f));
        } else if (codePoint < 0x10000) {
            bytes.push(0xe0 | (codePoint >> 12));
            bytes.push(0x80 | ((codePoint >> 6) & 0x3f));
            bytes.push(0x80 | (codePoint & 0x3f));
        } else {
            bytes.push(0xf0 | (codePoint >> 18));
            bytes.push(0x80 | ((codePoint >> 12) & 0x3f));
            bytes.push(0x80 | ((codePoint >> 6) & 0x3f));
            bytes.push(0x80 | (codePoint & 0x3f));
        }
    }
    const out: Uint8Array = new Uint8Array(bytes.length);
    for (let k: number = 0; k < bytes.length; k++) {
        out[k] = bytes[k];
    }
    return out;
}

export function utf8Decode(bytes: Uint8Array): string {
    let out: string = "";
    let i: number = 0;
    while (i < bytes.length) {
        const first: number = bytes[i];
        if (first < 0x80) {
            out += String.fromCharCode(first);
            i++;
        } else if (first < 0xe0) {
            out += String.fromCharCode(((first & 0x1f) << 6) | (bytes[i + 1] & 0x3f));
            i += 2;
        } else if (first < 0xf0) {
            out += String.fromCharCode(((first & 0x0f) << 12) | ((bytes[i + 1] & 0x3f) << 6) | (bytes[i + 2] & 0x3f));
            i += 3;
        } else {
            const codePoint: number = ((first & 0x07) << 18) | ((bytes[i + 1] & 0x3f) << 12) |
                ((bytes[i + 2] & 0x3f) << 6) | (bytes[i + 3] & 0x3f);
            const offset: number = codePoint - 0x10000;
            out += String.fromCharCode(0xd800 + (offset >> 10), 0xdc00 + (offset & 0x3ff));
            i += 4;
        }
    }
    return out;
}

// ---- java.text.SimpleDateFormat（仅本切片用到的 token 面）----
export class SimpleDateFormat {
    private readonly pattern: string;

    constructor(pattern: string) {
        this.pattern = pattern;
    }

    // 对应 SimpleDateFormat.parse：默认 lenient（分量可溢出，由 Date 归一化），且允许尾随内容
    parse(source: string): Date | null {
        const spec: string[] = tokenizePattern(this.pattern);
        let regexText: string = "";
        const order: string[] = [];
        for (const token of spec) {
            if (token === "yyyy") {
                regexText += "([0-9]{1,4})";
                order.push(token);
            } else if (token === "MM" || token === "dd" || token === "HH" ||
                token === "mm" || token === "ss") {
                regexText += "([0-9]{1,2})";
                order.push(token);
            } else {
                regexText += escapeRegex(token);
            }
        }
        const match: RegExpExecArray | null = new RegExp(regexText).exec(source);
        if (match === null) {
            return null;
        }
        let year: number = 1970;
        let month: number = 1;
        let day: number = 1;
        let hour: number = 0;
        let minute: number = 0;
        let second: number = 0;
        for (let i: number = 0; i < order.length; i++) {
            const value: number = Number(match[i + 1]);
            if (order[i] === "yyyy") {
                year = value;
            } else if (order[i] === "MM") {
                month = value;
            } else if (order[i] === "dd") {
                day = value;
            } else if (order[i] === "HH") {
                hour = value;
            } else if (order[i] === "mm") {
                minute = value;
            } else {
                second = value;
            }
        }
        // lenient：Date 构造器按本地时区归一化溢出分量，等价 SimpleDateFormat 的 lenient 解析
        const parsed: Date = new Date(year, month - 1, day, hour, minute, second);
        // JS 把 0..99 年映射到 1900+；SimpleDateFormat 不这么干，显式纠回
        if (year >= 0 && year < 100) {
            parsed.setFullYear(year);
        }
        if (isNaN(parsed.getTime())) {
            return null;
        }
        return parsed;
    }

    format(date: Date): string {
        const spec: string[] = tokenizePattern(this.pattern);
        let out: string = "";
        for (const token of spec) {
            if (token === "yyyy") {
                out += padLeft(date.getFullYear().toString(), 4);
            } else if (token === "MM") {
                out += padLeft((date.getMonth() + 1).toString(), 2);
            } else if (token === "dd") {
                out += padLeft(date.getDate().toString(), 2);
            } else if (token === "HH") {
                out += padLeft(date.getHours().toString(), 2);
            } else if (token === "mm") {
                out += padLeft(date.getMinutes().toString(), 2);
            } else if (token === "ss") {
                out += padLeft(date.getSeconds().toString(), 2);
            } else {
                out += token;
            }
        }
        return out;
    }
}

function tokenizePattern(pattern: string): string[] {
    const tokens: string[] = [];
    let i: number = 0;
    while (i < pattern.length) {
        const ch: string = pattern.substring(i, i + 1);
        if ("yMdHms".indexOf(ch) < 0) {
            tokens.push(ch);
            i++;
            continue;
        }
        let run: number = 1;
        while (i + run < pattern.length && pattern.substring(i + run, i + run + 1) === ch) {
            run++;
        }
        tokens.push(joinRepeat(ch, run));
        i += run;
    }
    return tokens;
}

function joinRepeat(ch: string, run: number): string {
    let out: string = "";
    for (let i: number = 0; i < run; i++) {
        out += ch;
    }
    return out;
}

function escapeRegex(text: string): string {
    let out: string = "";
    for (let i: number = 0; i < text.length; i++) {
        const ch: string = text.charAt(i);
        if ("\\^$.|?*+()[]{}".indexOf(ch) >= 0) {
            out += "\\" + ch;
        } else {
            out += ch;
        }
    }
    return out;
}

function padLeft(text: string, width: number): string {
    let out: string = text;
    while (out.length < width) {
        out = "0" + out;
    }
    return out;
}

// ---- java.util.Calendar（只用到 get(Calendar.HOUR) 与 timeInMillis）----
export class CalendarInstance {
    private millis: number = Date.now();

    getInstance(): CalendarInstance {
        return new CalendarInstance();
    }

    getTimeInMillis(): number {
        return this.millis;
    }

    setTime(date: Date): void {
        this.millis = date.getTime();
    }

    // Calendar.HOUR：12 小时制（0..11）
    getHour12(): number {
        return new Date(this.millis).getHours() % 12;
    }
}

// ---- android.text.TextUtils.isEmpty ----
export function isTextEmpty(text: string | null): boolean {
    return text === null || text.length === 0;
}

// java.time.LocalDate#toEpochDay（按本地日历字段取日序，抵消时区差异）
function localEpochDay(date: Date): number {
    return Math.floor(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 86400000);
}

// java.util.logging 面：上游 LogUtils.kt 的 Throwable.printOnDebug()（替身不做 I/O）
export function printOnDebug(error: Object): void {
}

export function printStackTrace(error: Object): void {
}

// ---- DecimalFormat("#." + "#")：默认舍入 HALF_EVEN，小数点取 Locale 默认（zh_CN/C 下为 "."）----
function formatOneDecimal(value: number): string {
    const scaledFour: number = value * 4;
    if (Number.isInteger(scaledFour) && Math.abs(scaledFour % 2) === 1) {
        // 恰为十进制的 .25 / .75 边界：DecimalFormat 默认 HALF_EVEN（.25 舍、.75 入）
        const floorScaled: number = Math.floor(value * 10);
        const evenScaled: number = floorScaled % 2 === 0 ? floorScaled : floorScaled + 1;
        return renderOneDecimal(evenScaled);
    }
    const text: string = value.toFixed(1);
    return text.endsWith(".0") ? text.substring(0, text.length - 2) : text;
}

function renderOneDecimal(scaled: number): string {
    const intPart: number = Math.trunc(scaled / 10);
    const frac: number = scaled - intPart * 10;
    if (frac === 0) {
        return intPart.toString();
    }
    return intPart.toString() + "." + frac.toString();
}

export class StringUtils {
    /**
     * 将日期转换成昨天、今天、明天（StringUtils.kt:60）
     */
    static dateConvert(source: string, pattern: string): string {
        const format: SimpleDateFormat = new SimpleDateFormat(pattern);
        const calendar: CalendarInstance = new CalendarInstance();
        try {
            const date: Date | null = format.parse(source);
            if (date === null) {
                return "";
            }
            const curTime: number = calendar.getTimeInMillis();
            calendar.setTime(date);
            // 将 MISC 转换成 sec
            const difSec: number = Math.abs(Math.trunc((curTime - date.getTime()) / 1000));
            const difMin: number = Math.trunc(difSec / 60);
            const difHour: number = Math.trunc(difMin / 60);
            const difDate: number = Math.trunc(difHour / 60);
            const oldHour: number = calendar.getHour12();
            // 如果没有时间
            if (oldHour === 0) {
                // 比日期：昨天今天和明天
                if (difDate === 0) {
                    return "今天";
                }
                if (difDate < DAY_OF_YESTERDAY) {
                    return "昨天";
                }
                return new SimpleDateFormat("yyyy-MM-dd").format(date);
            }
            if (difSec < TIME_UNIT) {
                return difSec.toString() + "秒前";
            }
            if (difMin < TIME_UNIT) {
                return difMin.toString() + "分钟前";
            }
            if (difHour < HOUR_OF_DAY) {
                return difHour.toString() + "小时前";
            }
            if (difDate < DAY_OF_YESTERDAY) {
                return "昨天";
            }
            return new SimpleDateFormat("yyyy-MM-dd").format(date);
        } catch (error) {
            printOnDebug(error);
        }
        return "";
    }

    /**
     * 将日期字符串转换为「今天」「昨天」「N 天前」或标准日期格式（StringUtils.kt:109）
     */
    static formatFriendlyDate(dateString: string, pattern: string = "yyyy-MM-dd"): string {
        try {
            const format: SimpleDateFormat = new SimpleDateFormat(pattern);
            const date: Date | null = format.parse(dateString);
            if (date === null) {
                return dateString;
            }
            const inputEpochDay: number = localEpochDay(date);
            const todayEpochDay: number = localEpochDay(new Date());
            const daysBetween: number = todayEpochDay - inputEpochDay;
            if (daysBetween === 0) {
                return "今天";
            }
            if (daysBetween === 1) {
                return "昨天";
            }
            if (daysBetween >= 2 && daysBetween <= 5) {
                return daysBetween.toString() + "天前";
            }
            return dateString;
        } catch (error) {
            printStackTrace(error);
            return dateString;
        }
    }

    /**
     * 首字母大写（StringUtils.kt:132）
     */
    static toFirstCapital(str: string): string {
        return str.substring(0, 1).toUpperCase() + str.substring(1);
    }

    /**
     * 将文本中的半角字符转换成全角字符（StringUtils.kt:139）
     */
    static halfToFull(input: string): string {
        const chars: string[] = input.split("");
        for (let i: number = 0; i < chars.length; i++) {
            if (chars[i].charCodeAt(0) === 32) {
                // 半角空格
                chars[i] = String.fromCharCode(12288);
                continue;
            }
            if (chars[i].charCodeAt(0) >= 33 && chars[i].charCodeAt(0) <= 126) {
                // 其他符号都转换为全角
                chars[i] = String.fromCharCode(chars[i].charCodeAt(0) + 65248);
            }
        }
        return chars.join("");
    }

    /**
     * 字符串全角转换为半角（StringUtils.kt:162）
     */
    static fullToHalf(input: string): string {
        const chars: string[] = input.split("");
        for (let i: number = 0; i < chars.length; i++) {
            if (chars[i].charCodeAt(0) === 12288) {
                // 全角空格
                chars[i] = String.fromCharCode(32);
                continue;
            }
            if (chars[i].charCodeAt(0) >= 65281 && chars[i].charCodeAt(0) <= 65374) {
                chars[i] = String.fromCharCode(chars[i].charCodeAt(0) - 65248);
            }
        }
        return chars.join("");
    }

    /**
     * 中文大写数字转数字（StringUtils.kt:181）
     */
    static chineseNumToInt(chNum: string): number {
        let result: number = 0;
        let tmp: number = 0;
        let billion: number = 0;
        const cn: string[] = chNum.split("");

        // 「一零二五」形式（上游同样写死：matches() 要求整串单字，故与 length>1 互斥，属照抄的死分支）
        if (cn.length > 1 && SINGLE_CHINESE_DIGIT.test(chNum)) {
            for (let i: number = 0; i < cn.length; i++) {
                cn[i] = String.fromCharCode(48 + requireChnValue(cn[i]));
            }
            return parseIntStrict(cn.join(""), 10);
        }

        // 「一千零二十五」「一千二」形式
        try {
            for (let i: number = 0; i < cn.length; i++) {
                const tmpNum: number = requireChnValue(cn[i]);
                if (tmpNum === 100000000) {
                    result = (result + tmp) | 0;
                    result = Math.imul(result, tmpNum) | 0;
                    billion = (Math.imul(billion, 100000000) + result) | 0;
                    result = 0;
                    tmp = 0;
                } else if (tmpNum === 10000) {
                    result = (result + tmp) | 0;
                    result = Math.imul(result, tmpNum) | 0;
                    tmp = 0;
                } else if (tmpNum >= 10) {
                    if (tmp === 0) {
                        tmp = 1;
                    }
                    result = (result + Math.imul(tmpNum, tmp)) | 0;
                    tmp = 0;
                } else {
                    if (i >= 2 && i === cn.length - 1 && requireChnValue(cn[i - 1]) > 10) {
                        tmp = Math.trunc(Math.imul(tmpNum, requireChnValue(cn[i - 1])) / 10) | 0;
                    } else {
                        tmp = (Math.imul(tmp, 10) + tmpNum) | 0;
                    }
                }
            }
            result = (result + tmp + billion) | 0;
            return result;
        } catch (error) {
            return -1;
        }
    }

    /**
     * 字符串转数字（StringUtils.kt:237）
     */
    static stringToInt(str: string | null): number {
        if (str !== null) {
            const num: string = StringUtils.fullToHalf(str).replace(WHITESPACE_RUN, "");
            try {
                return parseIntStrict(num, 10);
            } catch (error) {
                return StringUtils.chineseNumToInt(num);
            }
        }
        return -1;
    }

    /**
     * 是否包含数字（StringUtils.kt:252）
     */
    static isContainNumber(company: string): boolean {
        return NUMBER_REGEX.test(company);
    }

    /**
     * 是否数字（StringUtils.kt:259）
     */
    static isNumeric(str: string): boolean {
        return NUMERIC_REGEX.test(str);
    }

    // wordCountFormat(words: Int) / wordCountFormat(wc: String?)：Kotlin 重载 → TS 重载声明
    static wordCountFormat(words: number): string;
    static wordCountFormat(wc: string | null): string;
    static wordCountFormat(value: number | string | null): string {
        if (typeof value === "number") {
            let wordsS: string = "";
            if (value > 0) {
                if (value > 10000) {
                    // words * 1.0f / 10000f.toDouble()：先落 Float（Math.fround），再除 Double
                    wordsS = formatOneDecimal(Math.fround(value * 1) / 10000.0) + "万字";
                } else {
                    wordsS = value.toString() + "字";
                }
            }
            return wordsS;
        }
        if (value === null) {
            return "";
        }
        let wordsS: string = "";
        if (StringUtils.isNumeric(value)) {
            const words: number = parseIntStrict(value, 10);
            if (words > 0) {
                if (words > 10000) {
                    wordsS = formatOneDecimal(Math.fround(words * 1) / 10000.0) + "万字";
                } else {
                    wordsS = words.toString() + "字";
                }
            }
        } else {
            wordsS = value;
        }
        return wordsS;
    }

    /**
     * 移除字符串首尾空字符的高效方法（利用 ASCII 值判断，包括全角空格）（StringUtils.kt:298）
     */
    static trim(s: string): string {
        if (isTextEmpty(s)) {
            return "";
        }
        let start: number = 0;
        const len: number = s.length;
        let end: number = len - 1;
        while (start < end && (s.charCodeAt(start) <= 0x20 || s.substring(start, start + 1) === "　")) {
            ++start;
        }
        while (start < end && (s.charCodeAt(end) <= 0x20 || s.substring(end, end + 1) === "　")) {
            --end;
        }
        ++end;
        return (start > 0 || end < len) ? s.substring(start, end) : s;
    }

    /**
     * 重复字符串（StringUtils.kt:316）
     */
    static repeat(str: string, n: number): string {
        let stringBuilder: string = "";
        for (let i: number = 0; i < n; i++) {
            stringBuilder += str;
        }
        return stringBuilder;
    }

    /**
     * 移除 UTF 头（解码 \\uXXXX 转义）（StringUtils.kt:327）
     */
    static removeUTFCharacters(data: string | null): string | null {
        if (data === null) {
            return null;
        }
        return data.replace(UNICODE_REGEX, (match: string, group1: string): string => {
            return String.fromCharCode(parseIntStrict(group1, 16));
        });
    }

    /**
     * 压缩字符串（StringUtils.kt:337）
     * 上游在 finish/close 之前就取 ByteArrayOutputStream：只拿到 10 字节 gzip 头（照抄）。
     */
    static compress(str: string): StringResult {
        if (str.length === 0) {
            return StringResult.success(str);
        }
        const out: ByteSink = new ByteSink();
        let gzip: GzipWriterHandle | null = null;
        try {
            gzip = requireGzipProvider().openWriter(out);
            gzip.write(utf8Encode(str));
            return StringResult.success(base64Encode(out.toByteArray()));
        } catch (error) {
            return StringResult.failure("IOException: " + String(error));
        } finally {
            if (gzip !== null) {
                try {
                    gzip.close();
                } catch (closeError) {
                    // 上游 gzip?.runCatching { close() }：吞掉
                }
            }
            try {
                out.close();
            } catch (closeError) {
                // 上游 out.runCatching { close() }：吞掉
            }
        }
    }

    /**
     * 解压字符串（StringUtils.kt:363）
     */
    static unCompress(str: string): StringResult {
        const outputStream: ByteSink = new ByteSink();
        let inputStream: ByteArrayInputStream | null = null;
        let ginZip: GzipReaderHandle | null = null;
        try {
            const compressed: Uint8Array = base64Decode(str);
            inputStream = new ByteArrayInputStream(compressed);
            ginZip = requireGzipProvider().openReader(inputStream);
            ginZip.copyTo(outputStream);
            return StringResult.success(outputStream.toStringUtf8());
        } catch (error) {
            return StringResult.failure("IOException: " + String(error));
        } finally {
            if (ginZip !== null) {
                try {
                    ginZip.close();
                } catch (closeError) {
                    // 吞掉
                }
            }
            if (inputStream !== null) {
                try {
                    inputStream = inputStream;
                } catch (closeError) {
                    // 吞掉
                }
            }
            try {
                outputStream.close();
            } catch (closeError) {
                // 吞掉
            }
        }
    }
}
