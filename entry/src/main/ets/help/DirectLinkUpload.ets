/**
 * 上游：app/src/main/java/io/legado/app/help/DirectLinkUpload.kt（116 行）
 *
 * 直链上传：upLoad（校验 uploadUrl/downloadUrlRule → 可选压缩 → AnalyzeUrl.upload → 用下载地址规则解析）
 * + defaultRules（assets/defaultData/directLinkUpload.json 的 3 条内置）/ getRule / getConfig / putConfig /
 * delConfig / getSummary。Rule 字段名与构造默认值（compress=false）、toString=summary 逐字对齐。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H6」）：
 *  - `splitties.init.appCtx.assets.open("defaultData/directLinkUpload.json")` → 本端无 assets 通道、rawfile 里
 *    也没有该文件：按 DefaultData 先例把上游 JSON 原文内联为 DEFAULT_RULES_JSON 再解析（对象逐字一致）；
 *  - `ACache.get(cacheDir = false)`（filesDir/ACache）→ ACache.getByDir(<filesDir>/ACache)，filesDir 经
 *    configureFilesDir 注入（上游 appCtx.filesDir）；未注入时显式抛「filesDir 未注入」；
 *  - `appCtx.externalCache` → cacheDir 经 configureCacheDir 注入（与 AppModule 既有 C 类口径一致）；
 *  - `AnalyzeUrl(url).upload(...)` → 可注入传输端口 DirectLinkUploadTransport（默认实现见
 *    DirectLinkUploadTransport.ets，走产品 help/http 栈；未注入时用默认实现）；
 *  - `AnalyzeRule().setContent(res.body, res.url).setCoroutineContext(coroutineContext).getString(rule)` →
 *    产品 AnalyzeRule.setContent(content, baseUrl) + getString(rule)（本端 AnalyzeRule 不建模协程上下文；
 *    res.body 为 null 时传 ''（上游 setContent 的 content 可空））；
 *  - `ZipUtils.zipByteArray`（上游同步）→ 产品 ZipUtils.zipByteArray 返回 Promise，调用处 await；
 *    `File.createFileReplace()` → FileUtils.createFileWithReplace(path)；写入临时 zip；
 *  - `java.io.File`（输入文件/临时 zip）→ UploadLocalFile（见 DirectLinkUploadTransport.ets）；
 *  - Kotlin 嵌套 data class `DirectLinkUpload.Rule` → 顶层类 `DirectLinkUploadRule`（字段 mutable + toString）。
 */
import { util } from '@kit.ArkTS';
import { NoStackTraceException } from '../exception/NoStackTraceException';
import { AnalyzeRule } from '../model/analyzeRule/AnalyzeRule';
import { ACache } from '../utils/ACache';
import { FileUtils } from '../utils/FileUtils';
import { ZipUtils } from '../utils/ZipUtils';
import type { StrResponse } from './http/StrResponse';
import { HttpDirectLinkUploadTransport, UploadLocalFile } from './DirectLinkUploadTransport';
import type { DirectLinkUploadTransport } from './DirectLinkUploadTransport';

/** 上游 help/DirectLinkUpload.kt 的 const val ruleFileName */
export const DIRECT_LINK_RULE_FILE_NAME: string = 'directLinkUploadRule.json';

/** 上游 assets/defaultData/directLinkUpload.json 原文（3 条内置规则；见文件头平台替换） */
const DEFAULT_RULES_JSON: string = "[\n  {\n    \"uploadUrl\": \"https://sy.nyasama.net/shuyuan,{\\\"method\\\":\\\"POST\\\",\\\"body\\\": {\\\"file\\\": \\\"fileRequest\\\"},\\\"type\\\": \\\"multipart/form-data\\\"}\",\n    \"downloadUrlRule\": \"$.data@js:if (result == '') \\n '' \\n else \\n 'https://shuyuan.nyasama.net/shuyuan/' + result\",\n    \"summary\": \"喵公子网盘①(有效期30天·香港G口)\",\n    \"compress\": false\n  },\n  {\n    \"uploadUrl\": \"https://sy.mgz6.com/shuyuan,{\\\"method\\\":\\\"POST\\\",\\\"body\\\": {\\\"file\\\": \\\"fileRequest\\\"},\\\"type\\\": \\\"multipart/form-data\\\"}\",\n    \"downloadUrlRule\": \"$.data@js:if (result == '') \\n '' \\n else \\n 'https://shuyuan.mgz6.com/shuyuan/' + result\",\n    \"summary\": \"喵公子网盘②(有效期7天)\",\n    \"compress\": false\n  },\n  {\n    \"uploadUrl\": \"http://v2.jt12.eu/up-v2.php,{\\\"method\\\":\\\"POST\\\",\\\"body\\\": {\\\"file\\\": \\\"fileRequest\\\"},\\\"type\\\": \\\"multipart/form-data\\\"}\",\n    \"downloadUrlRule\": \"$.msg\",\n    \"summary\": \"橘涂书源网盘2.0 Beta(永久有效)\",\n    \"compress\": false\n  }\n]";

/** 上游 DirectLinkUpload.Rule（嵌套 data class → 顶层类；var 字段 + toString=summary） */
export class DirectLinkUploadRule {
  uploadUrl: string;
  downloadUrlRule: string;
  summary: string;
  compress: boolean;

  constructor(uploadUrl: string, downloadUrlRule: string, summary: string, compress: boolean = false) {
    this.uploadUrl = uploadUrl;
    this.downloadUrlRule = downloadUrlRule;
    this.summary = summary;
    this.compress = compress;
  }

  toString(): string {
    return this.summary;
  }
}

function utf8Encode(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text);
}

function stringField(obj: Record<string, Object>, key: string): string {
  const value: Object | undefined = obj[key];
  if (value === undefined || value === null) {
    return '';
  }
  return String(value);
}

function booleanField(obj: Record<string, Object>, key: string): boolean {
  const value: Object | undefined = obj[key];
  if (value === undefined || value === null) {
    return false;
  }
  if (typeof value === 'boolean') {
    return value as boolean;
  }
  return String(value) === 'true';
}

function ruleFromObject(obj: Record<string, Object>): DirectLinkUploadRule {
  return new DirectLinkUploadRule(
    stringField(obj, 'uploadUrl'),
    stringField(obj, 'downloadUrlRule'),
    stringField(obj, 'summary'),
    booleanField(obj, 'compress')
  );
}

/** GSON.fromJsonObject<Rule>(json).getOrNull()：null/非对象/坏 JSON → null */
function parseRuleOrNull(json: string | null): DirectLinkUploadRule | null {
  if (json === null) {
    return null;
  }
  try {
    const parsed: Object = JSON.parse(json) as Object;
    if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return null;
    }
    return ruleFromObject(parsed as Record<string, Object>);
  } catch (e) {
    return null;
  }
}

/** GSON.fromJsonArray<Rule>(json).getOrThrow()（null 元素过滤） */
function parseRules(json: string): DirectLinkUploadRule[] {
  const raw: Object = JSON.parse(json) as Object;
  if (!Array.isArray(raw)) {
    throw new Error('期望 JSON 数组');
  }
  const out: DirectLinkUploadRule[] = [];
  for (const item of raw as Object[]) {
    if (item === null || item === undefined) {
      continue;
    }
    out.push(ruleFromObject(item as Record<string, Object>));
  }
  return out;
}

let filesDirProvider: (() => string) | null = null;
let cacheDirProvider: (() => string) | null = null;

/** 宿主注入 appCtx.filesDir（规则配置 ACache.get(cacheDir=false) 的根目录）。 */
export function configureFilesDir(provider: (() => string) | null): void {
  filesDirProvider = provider;
}

/** 宿主注入 appCtx.externalCache（压缩临时 zip 的根目录）。 */
export function configureCacheDir(provider: (() => string) | null): void {
  cacheDirProvider = provider;
}

/** 上游 object DirectLinkUpload */
export class DirectLinkUpload {
  /** 上游 const val ruleFileName（本端别名见 DIRECT_LINK_RULE_FILE_NAME） */
  static readonly RULE_FILE_NAME: string = DIRECT_LINK_RULE_FILE_NAME;

  private static defaultRulesValue: DirectLinkUploadRule[] | null = null;
  private static transport: DirectLinkUploadTransport = new HttpDirectLinkUploadTransport();

  /** 注入上传传输（重放/测试用）；null 还原默认 help/http 传输。 */
  static configureTransport(transport: DirectLinkUploadTransport | null): void {
    DirectLinkUpload.transport = transport === null ? new HttpDirectLinkUploadTransport() : transport;
  }

  private static cache(): ACache {
    const provider: (() => string) | null = filesDirProvider;
    if (provider === null) {
      throw new Error('DirectLinkUpload: filesDir 未注入（上游 appCtx.filesDir）');
    }
    return ACache.getByDir(provider() + '/ACache');
  }

  private static cacheDirectory(): string {
    const provider: (() => string) | null = cacheDirProvider;
    if (provider === null) {
      throw new Error('DirectLinkUpload: cacheDir 未注入（上游 appCtx.externalCache）');
    }
    return provider();
  }

  /**
   * 上游 suspend fun upLoad(fileName, file, contentType, rule = getRule()): String
   * 校验（isBlank 等价：trim 后为空）→ compress && contentType != application/zip 时压缩 → 传输 → 删临时文件 →
   * 下载地址规则解析（空则抛「上传失败,<body>」）。
   */
  static async upLoad(fileName: string, file: Object, contentType: string,
    rule: DirectLinkUploadRule = DirectLinkUpload.getRule()): Promise<string> {
    const url: string = rule.uploadUrl;
    if (url.trim().length === 0) {
      throw new NoStackTraceException('上传url未配置');
    }
    const downloadUrlRule: string = rule.downloadUrlRule;
    if (downloadUrlRule.trim().length === 0) {
      throw new NoStackTraceException('下载地址规则未配置');
    }
    let mFileName: string = fileName;
    let mFile: Object = file;
    let mContentType: string = contentType;
    if (rule.compress && contentType !== 'application/zip') {
      mFileName = fileName + '.zip';
      mContentType = 'application/zip';
      if (file instanceof UploadLocalFile) {
        const zipPath: string = FileUtils.getPath(DirectLinkUpload.cacheDirectory(), ['upload', mFileName]);
        const zipFile: string = FileUtils.createFileWithReplace(zipPath);
        await ZipUtils.zipFile((file as UploadLocalFile).path, zipFile);
        mFile = new UploadLocalFile(zipFile);
      } else if (file instanceof Uint8Array) {
        mFile = await ZipUtils.zipByteArray(file as Uint8Array, fileName);
      } else if (typeof file === 'string') {
        mFile = await ZipUtils.zipByteArray(utf8Encode(file as string), fileName);
      } else {
        mFile = await ZipUtils.zipByteArray(utf8Encode(JSON.stringify(file)), fileName);
      }
    }
    const res: StrResponse = await DirectLinkUpload.transport.upload(url, mFileName, mFile, mContentType);
    if (mFile instanceof UploadLocalFile) {
      (mFile as UploadLocalFile).delete();
    }
    const analyzeRule: AnalyzeRule = new AnalyzeRule();
    analyzeRule.setContent(res.body === null ? '' : res.body, res.url());
    const downloadUrl: string = analyzeRule.getString(downloadUrlRule);
    if (downloadUrl.trim().length === 0) {
      throw new NoStackTraceException('上传失败,' + res.body);
    }
    return downloadUrl;
  }

  /** 上游 val defaultRules: List<Rule> by lazy { assets/defaultData/directLinkUpload.json } */
  static get defaultRules(): DirectLinkUploadRule[] {
    if (DirectLinkUpload.defaultRulesValue === null) {
      DirectLinkUpload.defaultRulesValue = parseRules(DEFAULT_RULES_JSON);
    }
    return DirectLinkUpload.defaultRulesValue;
  }

  /** 上游 fun getRule(): Rule = getConfig() ?: defaultRules[0] */
  static getRule(): DirectLinkUploadRule {
    const config: DirectLinkUploadRule | null = DirectLinkUpload.getConfig();
    return config === null ? DirectLinkUpload.defaultRules[0] : config;
  }

  /** 上游 fun getConfig(): Rule? = ACache.get(cacheDir=false).getAsString(ruleFileName) → GSON */
  static getConfig(): DirectLinkUploadRule | null {
    const json: string | null = DirectLinkUpload.cache().getAsString(DirectLinkUpload.RULE_FILE_NAME);
    return parseRuleOrNull(json);
  }

  /** 上游 fun putConfig(rule: Rule) = ACache.get(cacheDir=false).put(ruleFileName, GSON.toJson(rule)) */
  static putConfig(rule: DirectLinkUploadRule): void {
    DirectLinkUpload.cache().put(DirectLinkUpload.RULE_FILE_NAME, JSON.stringify(rule));
  }

  /** 上游 fun delConfig() = ACache.get(cacheDir=false).remove(ruleFileName) */
  static delConfig(): void {
    DirectLinkUpload.cache().remove(DirectLinkUpload.RULE_FILE_NAME);
  }

  /** 上游 fun getSummary(): String = getRule().summary */
  static getSummary(): string {
    return DirectLinkUpload.getRule().summary;
  }
}
