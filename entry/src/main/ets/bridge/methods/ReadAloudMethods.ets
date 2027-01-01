/*
 * methods/ReadAloudMethods.ets —— 朗读家族 11 点（issue #571 批 1b 8 点 a 类纯投影 + 批 2 3 点 b 类组合/计算）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §朗读家族）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `readaloud.capability` | 无 | `object(ready,engines)` | `ReadAloud.shared().capability()`（`model/audio/ReadAloud.ets:117` → `help/audio/TtsEnginePort.ets` 的 `TtsEngineRegistry.capability`）+ `ReadAloudEngineCatalog.load(ReadAloudDeps.shared().httpEngines)`（`help/audio/ReadAloudEngineCatalog.ets:61`） | `ui/book/read/ReadAloudDelegate.kt:142-178`（syncConfiguredTtsVoices：系统项 + HTTP 源清单）+ `ui/book/readaloud/player/ReadAloudPlayerCoordinator.kt:87-110` + `data/repository/HttpTtsEngineRepository.kt:14`（observeAll） |
 * | `readaloud.voice.list` | `bookUrl?, limit?, cursor?` | `{items:[ReadAloudVoice],total,nextCursor}` | `AppModule.readAloudVoices.getVoices()`（`ui/book/readaloud/cast/CastVoicePoolScreen.ets:53`） | `data/repository/ReadAloudVoiceRepository.kt:28-29`（getVoices）+ `data/dao/ReadAloudVoiceDao.kt:31`（getVoices） |
 * | `cast.role.list` | `bookUrl:string, limit?, cursor?` | `{items:[CastCharacter],total,nextCursor}` | `AppModule.castCharacters.getByBook(bookUrl)`（`ui/book/readaloud/cast/CastRoleListScreen.ets:70`） | `help/readaloud/cast/CastAssignmentStore.kt:141-150`（sheetData → getByBook）+ `data/dao/CastCharacterDao.kt:20`（getByBook） |
 * | `cast.regex.list` | `limit?, cursor?` | `{items:[RegexCastRule],total,nextCursor,groups:[RegexCastGroup]}` | `AppModule.regexCastRules.all()` + `getGroups()`（`ui/book/readaloud/cast/RegexCastRuleScreen.ets:52-53`） | `help/readaloud/cast/RegexCastRuleStore.kt:106-107`（all）+ `:53-54`（listGroups）+ `data/dao/RegexCastRuleDao.kt:24`（all）+ `:53`（getGroups） |
 * | `voiceEffect.list` | `limit?, cursor?` | `{items:[VoiceEffectPreset],total,nextCursor}` | `AppModule.voiceEffects.getAll()`（`ui/book/readaloud/cast/CastEffectBgmScreen.ets:57`） | `help/readaloud/effect/VoiceEffectStore.kt:90-92`（list → getAll）+ `data/dao/VoiceEffectDao.kt:15`（getAll） |
 * | `bgmScene.list` | `bookUrl?, chapterIndex?, limit?, cursor?` | `{items:[BgmSceneMark],total,nextCursor}` | `AppModule.bgmScenes.getChapter(bookUrl, chapterIndex)`（`ui/book/readaloud/cast/CastEffectBgmScreen.ets:60`） | `help/readaloud/cast/BgmSceneStore.kt:40-41`（marks → getChapter）+ `data/dao/BgmSceneDao.kt:19`（getChapter） |
 * | `capsuleStyle.get` | `type?` | `CastCapsuleStyle` | `CastCapsuleStyleStore.raw(type)`（`ui/book/readaloud/cast/CastCapsuleStyleScreen.ets:277`） | `help/readaloud/cast/CastCapsuleStyleStore.kt:27-32`（ROLE/TYPES）+ `:55`（raw）+ `feature/reader/core/cast/CastCapsuleStyle.kt:13` |
 * | `cloudTts.list` | `limit?, cursor?` | `{items:[CloudTtsEngine],total,nextCursor}` | `AppModule.cloudTtsEngineRepository.getAll()`（`ui/book/readaloud/cloudtts/CloudTtsEngineScreen.ets:52`） | `data/repository/CloudTtsEngineRepository.kt:24-25`（getAll）+ `data/dao/CloudTtsEngineDao.kt:17`（getAll） |
 *
 * 纯投影：只读既有 DAO/仓储/Store，不写任何数据；列表类统一 `{items,total,nextCursor}`（见 ../BusPage.ets）。
 * 口径备注：
 *   - `readaloud.capability` 的 `ready` = 系统 TTS 平台能力可用（`TtsCapability.available`）；`engines` 为
 *     `ReadAloudEngineCatalog` 的系统项 + HTTP 源清单（未装配时只含系统项，不伪造 http 项）。上游无 capability 概念，
 *     系统引擎枚举属平台替身（`docs/known-deviations.md`「朗读引擎清单」条，TtsEnginePort.ets 文件头）。
 *   - `readaloud.voice.list` 的 doc 入参 `bookUrl?` 仅作契约兼容接收：`ReadAloudVoiceDao.getVoices()` 是表级全量查询
 *     （`CastVoicePoolScreen` 也不按书过滤），本方法不改写筛选语义。
 *   - `cast.regex.list` 的 doc 出参注明「含分组」：除统一分页三键外追加 `groups`（`getGroups()` 全量，无分页）。
 *   - `bgmScene.list` doc 入参只列 `bookUrl?`；`BgmSceneDao.getChapter` 需 `(bookUrl, chapterIndex)`，故补可选
 *     `chapterIndex`（缺省 -1）。两者任一不可用时返回空表（同 `CastEffectBgmScreen` 的 else 分支），不报错。
 *   - `capsuleStyle.get` doc 入参为「无」；`CastCapsuleStyleStore` 按 `type`（role/placeholder/bgm）存三类样式，故补可选
 *     `type`，缺省 `role`（`CastCapsuleStyleStore.ROLE`）；未知 type fail-closed 抛错，不静默回默认样式。
 *
 * ===== 批 2 追加 3 点（issue #571 批 2，b 类组合/计算；形状取自 doc §朗读家族）=====
 * | 方法 | 入参 | 出参 | 上游 / canonical |
 * |---|---|---|---|
 * | `cast.syntax.check` | `text:string`（JSON：`{markStart,markEnd,poolStart,poolEnd}`） | `{errors:string[]}` | 上游 `help/readaloud/cast/CastSyntaxStore.kt:25`（MAX_SYMBOL_CHARS=4）/`:28`（enum ValidationError）+ `:33-38`（Config）+ `:77-89`（validate：空→EMPTY、超长→TOO_LONG、池分隔撞包裹或四值重复→DUPLICATED）；本端 `feature/reader/core/cast/CastSyntaxStore.ets:validate`（同序，直接复用） |
 * | `multitts.inspect` | `filePath:string` | `{sources,unsupported,fatalCodes,skippedExisting,speakerCount,unmappedVars}` | 上游 Kotlin 无对应面（MultiTTS 语音包导入为鸿蒙端新增能力，`help/tts/PORTING.md`）；doc 依据 `ui/book/readaloud/multitts/MultiTtsImportScreen.ets:7/:23-24`；canonical `MultiTtsVoicePackImporter.inspectFrom`（`help/tts/MultiTtsVoicePackImporter.ets:87-99`，不落库）+ 结束 `release` 清临时解包目录 |
 * | `audio.playlist.get` | `bookUrl:string` | `{chapters:[{index,title,isVolume,tocLevel}],urls:string[]}` | 上游 `ui/book/audio/AudioPlayCoordinator.kt:67-85`（chapters flow：`bookRepository.flowChapters(bookUrl)` → `PlayerChapterUi(index,title,isVolume,tocLevel)`）+ `data/repository/BookRepository.kt:61-63`（flowChapters → `getChapterListFlow`）+ `data/dao/BookChapterDao.kt:27-28`（ORDER BY index）+ `ui/widget/components/player/PlayerTocPage.kt:39-44`（PlayerChapterUi 四字段）+ `data/entities/BookChapter.kt:43`（url 章节地址，即 `urls`）+ `data/dao/BookChapterDao.kt:21-22`（getChapterList，本端 `AppModule.chapters.getChapterList`） |
 *
 * 批 2 口径：
 *   - `cast.syntax.check`：`text` 为四个符号的 JSON 对象串（doc 只写「text:string（规则语法）」；四符单串无法无歧义）
 *     四个键必须全给且均为 string，缺键/类型错/非 JSON fail-closed 抛错；返回 `errors` 为 `ValidationError` 名
 *     列表（NONE → `[]`；否则单元素 `["EMPTY"|"TOO_LONG"|"DUPLICATED"]`，顺序同 `validate`）。不写盘。
 *   - `multitts.inspect`：`filePath` 原样作 `inspectFrom(root)` 的 root（zip 路径/uri 或目录 uri，同屏幕）；
 *     行投影 `sources`（engineCode/name/url/header/speakers[toneID,speakerName,tags]/unmappedVars/unmappedSpeakerFields）、
 *     `unsupported`（engineCode/name/type/reason）、`fatalCodes`、`skippedExisting`、`speakerCount`、`unmappedVars`。
 *     预检后无论成败都 `release(filePath)` 清临时目录（显式失败仍走 err 信封；release 失败只记日志不盖主结果）。
 *   - `audio.playlist.get`：`chapters` 只出上游 PlayerChapterUi 四字段（不复制 BookChapter 全实体）；
 *     `urls` 与 `chapters` 同序等长（`urls[i] = BookChapter.url`，即上游章节地址）；未知 bookUrl 返回空数组（DAO 无行），
 *     空 bookUrl fail-closed 抛错。不触发网络取流（纯读章节表）。
 */
import { AppModule } from '../../di/AppModule';
import { CastCharacter } from '../../data/entities/CastCharacter';
import { RegexCastRule } from '../../data/entities/RegexCastRule';
import { RegexCastGroup } from '../../data/entities/RegexCastGroup';
import { VoiceEffectPreset } from '../../data/entities/VoiceEffectPreset';
import { BgmSceneMark } from '../../data/entities/BgmSceneMark';
import { ReadAloudVoiceEntity } from '../../data/entities/ReadAloudVoiceEntity';
import { CloudTtsEngine } from '../../domain/model/readaloud/CloudTtsModels';
import { TtsEngineKind } from '../../domain/model/readaloud/TtsCatalogModels';
import { CastCapsuleStyle } from '../../feature/reader/core/cast/CastCapsuleStyle';
import { CastCapsuleStyleStore } from '../../feature/reader/core/cast/CastCapsuleStyleStore';
import { TtsCapability } from '../../help/audio/TtsEnginePort';
import { ReadAloudEngineCatalog, ReadAloudEngineEntry } from '../../help/audio/ReadAloudEngineCatalog';
import { ReadAloud } from '../../model/audio/ReadAloud';
import { ReadAloudDeps } from '../../service/audio/ReadAloudDeps';
import { BookChapter } from '../../data/entities/BookChapter';
import { CastSyntaxStore, Config, ValidationError } from '../../feature/reader/core/cast/CastSyntaxStore';
import { MultiTtsHttpSourceDraft, MultiTtsUnsupportedEngine } from '../../model/tts/MultiTtsModels';
import { MultiTtsImportInspection, MultiTtsVoicePackImporter } from '../../help/tts/MultiTtsVoicePackImporter';
import { Logger } from '../../utils/AppLog';
import { BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn, arktsCodeOf, errorMessageOf,
  paramInt, paramString } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

function engineKindOf(kind: TtsEngineKind): string {
  if (kind === TtsEngineKind.Http) {
    return 'http';
  }
  if (kind === TtsEngineKind.Cloud) {
    return 'cloud';
  }
  return 'system';
}

function engineRow(entry: ReadAloudEngineEntry): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', entry.id);
  row.set('kind', engineKindOf(entry.kind));
  row.set('engineId', entry.engineId);
  row.set('displayName', entry.displayName);
  row.set('providerName', entry.providerName);
  row.set('available', entry.available);
  row.set('reason', entry.reason);
  return row;
}

function voiceRow(item: ReadAloudVoiceEntity): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', item.id);
  row.set('engineType', item.engineType);
  row.set('engineId', item.engineId);
  row.set('speakerId', item.speakerId);
  row.set('displayName', item.displayName);
  row.set('traitsJson', item.traitsJson);
  row.set('emotionCatalogJson', item.emotionCatalogJson);
  row.set('managedBy', item.managedBy);
  row.set('enabled', item.enabled);
  row.set('available', item.available);
  row.set('excluded', item.excluded);
  row.set('revision', item.revision);
  row.set('createdAt', item.createdAt);
  row.set('updatedAt', item.updatedAt);
  return row;
}

function castRoleRow(character: CastCharacter): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', character.id);
  row.set('bookUrl', character.bookUrl);
  row.set('name', character.name);
  row.set('poolLabel', character.poolLabel);
  row.set('voiceId', character.voiceId);
  row.set('voiceEffect', character.voiceEffect);
  row.set('sortOrder', character.sortOrder);
  row.set('bubbleRuleJson', character.bubbleRuleJson);
  row.set('createdAt', character.createdAt);
  row.set('updatedAt', character.updatedAt);
  return row;
}

function regexRuleRow(rule: RegexCastRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', rule.id);
  row.set('name', rule.name);
  row.set('pattern', rule.pattern);
  row.set('useRegex', rule.useRegex);
  row.set('poolKind', rule.poolKind);
  row.set('poolId', rule.poolId);
  row.set('itemId', rule.itemId);
  row.set('voiceEffect', rule.voiceEffect);
  row.set('groupId', rule.groupId);
  row.set('enabled', rule.enabled);
  row.set('order', rule.order);
  row.set('scope', rule.scope);
  row.set('excludeScope', rule.excludeScope);
  row.set('createdAt', rule.createdAt);
  row.set('updatedAt', rule.updatedAt);
  return row;
}

function regexGroupRow(group: RegexCastGroup): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', group.id);
  row.set('name', group.name);
  row.set('parentId', group.parentId);
  row.set('order', group.order);
  row.set('enabled', group.enabled);
  row.set('createdAt', group.createdAt);
  row.set('updatedAt', group.updatedAt);
  return row;
}

function voiceEffectRow(preset: VoiceEffectPreset): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('name', preset.name);
  row.set('pitch', preset.pitch);
  row.set('speed', preset.speed);
  row.set('reverbPreset', preset.reverbPreset);
  row.set('metal', preset.metal);
  row.set('enabled', preset.enabled);
  row.set('order', preset.order);
  row.set('builtin', preset.builtin);
  row.set('createdAt', preset.createdAt);
  row.set('updatedAt', preset.updatedAt);
  return row;
}

function bgmSceneRow(mark: BgmSceneMark): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('bookUrl', mark.bookUrl);
  row.set('chapterIndex', mark.chapterIndex);
  row.set('paragraphOrdinal', mark.paragraphOrdinal);
  row.set('poolName', mark.poolName);
  row.set('trackName', mark.trackName);
  row.set('enabled', mark.enabled);
  row.set('volume', mark.volume);
  row.set('createdAt', mark.createdAt);
  row.set('updatedAt', mark.updatedAt);
  return row;
}

function capsuleStyleRow(style: CastCapsuleStyle): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('cornerRadius', style.cornerRadius);
  row.set('bgColor', style.bgColor);
  row.set('bgColorNight', style.bgColorNight);
  row.set('bgImage', style.bgImage);
  row.set('bgImageNight', style.bgImageNight);
  row.set('avatarRadius', style.avatarRadius);
  row.set('avatarScale', style.avatarScale);
  row.set('avatarDx', style.avatarDx);
  row.set('avatarDy', style.avatarDy);
  row.set('showAvatar', style.showAvatar);
  row.set('showName', style.showName);
  row.set('showPool', style.showPool);
  return row;
}

function cloudTtsRow(engine: CloudTtsEngine): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', engine.id);
  row.set('name', engine.name);
  row.set('provider', engine.provider);
  row.set('baseUrl', engine.baseUrl);
  row.set('apiKey', engine.apiKey);
  row.set('secretKey', engine.secretKey);
  row.set('region', engine.region);
  row.set('appId', engine.appId);
  row.set('model', engine.model);
  row.set('optionsJson', engine.optionsJson);
  row.set('enabled', engine.enabled);
  row.set('createdAt', engine.createdAt);
  row.set('updatedAt', engine.updatedAt);
  return row;
}

async function runReadAloudCapability(): Promise<BusMap> {
  const capability: TtsCapability = ReadAloud.shared().capability();
  const engines: ReadAloudEngineEntry[] =
    await ReadAloudEngineCatalog.load(ReadAloudDeps.shared().httpEngines);
  const engineRows: Array<Object> = [];
  for (let i = 0; i < engines.length; i++) {
    engineRows.push(engineRow(engines[i]));
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('ready', capability.available);
  payload.set('engines', engineRows);
  return payload;
}

async function runVoiceList(params: BusMap): Promise<BusMap> {
  const voices: ReadAloudVoiceEntity[] = await AppModule.readAloudVoices.getVoices();
  const rows: Array<Object> = [];
  for (let i = 0; i < voices.length; i++) {
    rows.push(voiceRow(voices[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runCastRoleList(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('cast.role.list 需要 bookUrl');
  }
  const casts: CastCharacter[] = await AppModule.castCharacters.getByBook(bookUrl);
  const rows: Array<Object> = [];
  for (let i = 0; i < casts.length; i++) {
    rows.push(castRoleRow(casts[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runRegexList(params: BusMap): Promise<BusMap> {
  const rules: RegexCastRule[] = await AppModule.regexCastRules.all();
  const groups: RegexCastGroup[] = await AppModule.regexCastRules.getGroups();
  const rows: Array<Object> = [];
  for (let i = 0; i < rules.length; i++) {
    rows.push(regexRuleRow(rules[i]));
  }
  const groupRows: Array<Object> = [];
  for (let i = 0; i < groups.length; i++) {
    groupRows.push(regexGroupRow(groups[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  const payload: BusMap = pagePayload(pageSlice(rows, query), total, query);
  payload.set('groups', groupRows);
  return payload;
}

async function runVoiceEffectList(params: BusMap): Promise<BusMap> {
  const presets: VoiceEffectPreset[] = await AppModule.voiceEffects.getAll();
  const rows: Array<Object> = [];
  for (let i = 0; i < presets.length; i++) {
    rows.push(voiceEffectRow(presets[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runBgmSceneList(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  const chapterIndex: number = paramInt(params, 'chapterIndex') ?? -1;
  let marks: BgmSceneMark[] = [];
  if (bookUrl.length > 0 && chapterIndex >= 0) {
    marks = await AppModule.bgmScenes.getChapter(bookUrl, chapterIndex);
  }
  const rows: Array<Object> = [];
  for (let i = 0; i < marks.length; i++) {
    rows.push(bgmSceneRow(marks[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runCapsuleStyleGet(params: BusMap): Promise<BusMap> {
  const requested: string = paramString(params, 'type') ?? CastCapsuleStyleStore.ROLE;
  if (CastCapsuleStyleStore.TYPES.indexOf(requested) < 0) {
    throw new Error('capsuleStyle.get 未知 type（应为 role/placeholder/bgm）：' + requested);
  }
  return capsuleStyleRow(CastCapsuleStyleStore.raw(requested));
}

async function runCloudTtsList(params: BusMap): Promise<BusMap> {
  const engines: CloudTtsEngine[] = await AppModule.cloudTtsEngineRepository.getAll();
  const rows: Array<Object> = [];
  for (let i = 0; i < engines.length; i++) {
    rows.push(cloudTtsRow(engines[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

class ReadAloudCapabilityHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runReadAloudCapability().then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class VoiceListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runVoiceList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CastRoleListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCastRoleList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RegexListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRegexList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class VoiceEffectListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runVoiceEffectList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class BgmSceneListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runBgmSceneList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CapsuleStyleGetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCapsuleStyleGet(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CloudTtsListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCloudTtsList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

function castSyntaxValueOf(raw: Record<string, Object>, key: string): string {
  const value: Object | undefined = raw[key];
  if (value === undefined || value === null || typeof value !== 'string') {
    throw new Error('cast.syntax.check text 缺少字符串字段：' + key);
  }
  return value as string;
}

function parseCastConfigText(text: string): Config {
  if (text.trim().length === 0) {
    throw new Error('cast.syntax.check 需要 text（JSON：markStart/markEnd/poolStart/poolEnd）');
  }
  let parsed: Object | null = null;
  try {
    parsed = JSON.parse(text) as Object;
  } catch (error) {
    throw new Error('cast.syntax.check text 非合法 JSON');
  }
  if (parsed === null || parsed === undefined || typeof parsed !== 'object') {
    throw new Error('cast.syntax.check text 需为 JSON 对象（markStart/markEnd/poolStart/poolEnd）');
  }
  const raw: Record<string, Object> = parsed as Record<string, Object>;
  return new Config(castSyntaxValueOf(raw, 'markStart'), castSyntaxValueOf(raw, 'markEnd'),
    castSyntaxValueOf(raw, 'poolStart'), castSyntaxValueOf(raw, 'poolEnd'));
}

function validationErrorName(error: ValidationError): string {
  if (error === ValidationError.EMPTY) {
    return 'EMPTY';
  }
  if (error === ValidationError.TOO_LONG) {
    return 'TOO_LONG';
  }
  if (error === ValidationError.DUPLICATED) {
    return 'DUPLICATED';
  }
  return 'NONE';
}

async function runCastSyntaxCheck(params: BusMap): Promise<BusMap> {
  const text: string | null = paramString(params, 'text');
  if (text === null) {
    throw new Error('cast.syntax.check 需要 text');
  }
  const config: Config = parseCastConfigText(text);
  const error: ValidationError = CastSyntaxStore.validate(config);
  const errors: string[] = [];
  if (error !== ValidationError.NONE) {
    errors.push(validationErrorName(error));
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('errors', errors);
  return payload;
}

function multiTtsSourceRow(draft: MultiTtsHttpSourceDraft): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('engineCode', draft.engineCode);
  row.set('name', draft.name);
  row.set('url', draft.url);
  row.set('header', draft.header);
  const speakers: Array<Object> = [];
  for (let i = 0; i < draft.speakers.length; i++) {
    const speaker = draft.speakers[i];
    const speakerRow: BusMap = new Map<string, Object | null>();
    speakerRow.set('toneID', speaker.toneID);
    speakerRow.set('speakerName', speaker.speakerName);
    speakerRow.set('tags', speaker.tags);
    speakers.push(speakerRow);
  }
  row.set('speakers', speakers);
  row.set('unmappedVars', draft.unmappedVars);
  row.set('unmappedSpeakerFields', draft.unmappedSpeakerFields);
  return row;
}

function multiTtsUnsupportedRow(item: MultiTtsUnsupportedEngine): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('engineCode', item.engineCode);
  row.set('name', item.name);
  row.set('type', item.type);
  row.set('reason', item.reason);
  return row;
}

function multiTtsInspectionPayload(inspection: MultiTtsImportInspection): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  const sources: Array<Object> = [];
  for (let i = 0; i < inspection.sources.length; i++) {
    sources.push(multiTtsSourceRow(inspection.sources[i]));
  }
  const unsupported: Array<Object> = [];
  for (let i = 0; i < inspection.unsupported.length; i++) {
    unsupported.push(multiTtsUnsupportedRow(inspection.unsupported[i]));
  }
  payload.set('sources', sources);
  payload.set('unsupported', unsupported);
  payload.set('fatalCodes', inspection.fatalCodes);
  payload.set('skippedExisting', inspection.skippedExisting);
  payload.set('speakerCount', inspection.speakerCount);
  payload.set('unmappedVars', inspection.unmappedVars);
  return payload;
}

async function runMultiTtsInspect(params: BusMap): Promise<BusMap> {
  const filePath: string = paramString(params, 'filePath') ?? '';
  if (filePath === '') {
    throw new Error('multitts.inspect 需要 filePath');
  }
  const importer: MultiTtsVoicePackImporter = AppModule.multiTtsVoicePackImporter;
  try {
    const inspection: MultiTtsImportInspection = await importer.inspectFrom(filePath);
    return multiTtsInspectionPayload(inspection);
  } finally {
    try {
      await importer.release(filePath);
    } catch (releaseError) {
      Logger.warn('multitts.inspect release failed: ' + (releaseError as Error).message);
    }
  }
}

function audioPlaylistChapterRow(chapter: BookChapter): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('index', chapter.index);
  row.set('title', chapter.title);
  row.set('isVolume', chapter.isVolume);
  row.set('tocLevel', chapter.tocLevel);
  return row;
}

async function runAudioPlaylistGet(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('audio.playlist.get 需要 bookUrl');
  }
  const chapters: BookChapter[] = await AppModule.chapters.getChapterList(bookUrl);
  const rows: Array<Object> = [];
  const urls: string[] = [];
  for (let i = 0; i < chapters.length; i++) {
    rows.push(audioPlaylistChapterRow(chapters[i]));
    urls.push(chapters[i].url);
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('chapters', rows);
  payload.set('urls', urls);
  return payload;
}

class CastSyntaxCheckHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCastSyntaxCheck(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class MultiTtsInspectHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runMultiTtsInspect(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class AudioPlaylistGetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runAudioPlaylistGet(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function readAloudMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'readaloud.capability', params: '', returns: 'object(ready,engines)', handler: new ReadAloudCapabilityHandler() },
    { name: 'readaloud.voice.list', params: 'bookUrl:string?, limit:int?, cursor:string?', returns: 'object(items:ReadAloudVoice[],total,nextCursor)', handler: new VoiceListHandler() },
    { name: 'cast.role.list', params: 'bookUrl:string, limit:int?, cursor:string?', returns: 'object(items:CastCharacter[],total,nextCursor)', handler: new CastRoleListHandler() },
    { name: 'cast.regex.list', params: 'limit:int?, cursor:string?', returns: 'object(items:RegexCastRule[],total,nextCursor,groups:RegexCastGroup[])', handler: new RegexListHandler() },
    { name: 'voiceEffect.list', params: 'limit:int?, cursor:string?', returns: 'object(items:VoiceEffectPreset[],total,nextCursor)', handler: new VoiceEffectListHandler() },
    { name: 'bgmScene.list', params: 'bookUrl:string?, chapterIndex:int?, limit:int?, cursor:string?', returns: 'object(items:BgmSceneMark[],total,nextCursor)', handler: new BgmSceneListHandler() },
    { name: 'capsuleStyle.get', params: 'type:string?', returns: 'CastCapsuleStyle', handler: new CapsuleStyleGetHandler() },
    { name: 'cloudTts.list', params: 'limit:int?, cursor:string?', returns: 'object(items:CloudTtsEngine[],total,nextCursor)', handler: new CloudTtsListHandler() },
    { name: 'cast.syntax.check', params: 'text:string', returns: 'object(errors)', handler: new CastSyntaxCheckHandler() },
    { name: 'multitts.inspect', params: 'filePath:string', returns: 'object(sources,unsupported,fatalCodes,skippedExisting,speakerCount,unmappedVars)', handler: new MultiTtsInspectHandler() },
    { name: 'audio.playlist.get', params: 'bookUrl:string', returns: 'object(chapters,urls)', handler: new AudioPlaylistGetHandler() }
  ];
}
