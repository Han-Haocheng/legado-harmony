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
 *
 * ===== 批 3b 写路径 9 点（issue #571 c 类；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | 上游依据（文件:行） | canonical |
 * |---|---|---|---|---|
 * | `readaloud.voice.save` | `patch:object（含 id）` | `ReadAloudVoice` | `data/repository/ReadAloudVoiceRepository.kt:40-49`（upsertVoice：HTTP 孤儿守卫 + dao.upsertVoice）+ `domain/gateway/ReadAloudVoiceGateway.kt:15`；doc 依据 `CastVoicePoolScreen.ets:96-110`（updatedAt=now + upsertVoice） | `AppModule.readAloudVoices.getVoice`（`ReadAloudVoiceDaoImpl.ets:119`）→ `AppModule.readAloudVoiceRepository.upsertVoice`（`ReadAloudVoiceRepositoryImpl.ets:69-80`，与上游同一份孤儿守卫）+ 回读 `getVoice` |
 * | `cast.role.bind` | `bookUrl:string, roleId:string, voiceId:string` | `{bound}` | `help/readaloud/cast/BookCastStore.kt:123-180`（updateCharacter：ensureVoice → castCharacterDao.update → bindUserVoice）+ `help/readaloud/cast/CastVoicePicker.kt:58-91`（bindUserVoice）；doc 依据 `ReadAloudRouteScreen.ets:512` + `ReadAloudViewModel.ets:416-447`（BindCastVoice = cast_characters.voiceId 更新） | `AppModule.castCharacters.getByBook` / `update`（`CastCharacterDaoImpl.ets`）；**doc `roleId:number` 与实体主键 `id:string`（`data/entities/CastCharacter.ets:95`）冲突，本片按上游/实体落 `roleId:string`** |
 * | `cast.regex.save` | `rule:object` | `RegexCastRule` | `help/readaloud/cast/RegexCastRuleStore.kt:112-121`（save：voiceEffect trim+take(24)；id==0 → insert 否则 update(updatedAt=now)）+ `ui/book/readaloud/cast/RegexCastRuleViewModel.kt:78-82`；doc 依据 `RegexCastRuleScreen（RegexCastRuleDao 写面）` | 既有 `RegexCastRuleStore.save`（`RegexCastRuleStore.ets:195-204`；用 AppModule 的 regexCastRules/voicePool/bgmPool/readAloudVoices/book 构造） |
 * | `cast.regex.delete` | `id:int` | `{removed}` | `help/readaloud/cast/RegexCastRuleStore.kt:123-125`（delete）+ `RegexCastRuleViewModel.kt:96-100`（按 id 找规则 → store.delete）；doc 依据 `RegexCastRuleScreen.ets:99` | 既有 `RegexCastRuleStore.delete`（`RegexCastRuleStore.ets:207-209`）+ `RegexCastRuleStore.all`（`:185-187`）定位 |
 * | `voiceEffect.save` | `patch:object` | `VoiceEffectPreset` | `help/readaloud/effect/VoiceEffectStore.kt:104-120`（save：新建 order=max+1、createdAt=now；同名覆盖保留 builtin/createdAt、updatedAt=now）+ `ui/book/readaloud/cast/VoiceEffectViewModel.kt:92-104`（name trim 非空）；doc 依据 `CastEffectBgmScreen.ets:50-56` | 既有 `VoiceEffectStore.save`（`VoiceEffectStore.ets:146-163`；用 `AppModule.voiceEffects/castCharacters` 构造）+ `AppModule.voiceEffects.getOne` 回读 |
 * | `bgmScene.save` | `patch:object` | `BgmSceneMark` | `help/readaloud/cast/BgmSceneStore.kt:117-141`（put：poolName/trackName trim、volume null 保留旧值或 1、clamp 0..1 → bgmSceneDao.put）+ `ui/book/read/ReadAloudCastDelegate.kt:513-534`（setBgmScene）；doc 依据 `CastEffectBgmScreen.ets:51-56` | `AppModule.bgmScenes.getChapter`（`BgmSceneDaoImpl.ets:17`）/ `put`（`:42`）；BgmSceneStore 未入组合根（依赖 BgmPrefsPort/BgmFsPort 产品实现缺失，见 PR 缺口） |
 * | `capsuleStyle.set` | `type:string?, patch:object` | `CastCapsuleStyle` | `help/readaloud/cast/CastCapsuleStyleStore.kt:72-77`（set：换快照、失效夜间缓存、putString.apply、signature++）+ `ui/book/readaloud/cast/CastCapsuleStyleScreen.kt:130-133`（applyStyle）；doc 依据 `CastCapsuleStyleScreen.ets:25-26` | 既有 `CastCapsuleStyleStore.set`（`CastCapsuleStyleStore.ets:164-174`）+ `raw`（`:115-133`） |
 * | `cloudTts.save` | `patch:object` | `CloudTtsEngine` | `ui/book/readaloud/cloudtts/CloudTtsViewModel.kt:527-532`（saveEngine → engineGateway.upsert）+ `:649-681`（buildEngine：provider/name/apiKey/AWS secret/region-or-baseUrl/Volcengine appId 校验，trim，optionsJson 空→"{}"，id=old?.id ?: Uuid，createdAt 保留，updatedAt=now）+ `data/repository/CloudTtsEngineRepository.kt:36-38`（upsert → 凭据加密）；doc 依据 `CloudTtsEngineScreen.ets:82-109` | `AppModule.cloudTtsEngineRepository.get`（`CloudTtsEngineRepository.ets:49`）/ `upsert`（`:60-62`） |
 * | `cloudTts.delete` | `id:string` | `{removed}` | `CloudTtsViewModel.kt:1156-1163`（deleteEngine：先删该引擎全部音色 → engineGateway.delete → 默认引擎重置）+ `CloudTtsEngineRepository.kt:40-42`（delete）；doc 依据 `CloudTtsEngineScreen.ets:96-109` | `AppModule.readAloudVoices.getVoices/deleteVoice`（`ReadAloudVoiceDaoImpl.ets:38/135`）+ `AppModule.cloudTtsEngineRepository.get/delete`（`CloudTtsEngineRepository.ets:49/65`）；**doc `id:number` 与实体 `CloudTtsEngine.id:string`（`CloudTtsModels.ets:14`）冲突，本片按上游/实体落 `id:string`** |
 *
 * 批 3b 口径：写操作全部走既有 Store/Repository/DAO canonical；`patch`/`rule` 字段严格校验类型（present 但类型不符抛错，不静默忽略）；
 * 缺 patch 非 Map 由 handler 走 `BUS_BAD_REQUEST`，其余校验失败/不存在/未落库抛 Error → `ARKTS_ERROR` err 信封。
 * `readaloud.voice.save` 与上游同一份孤儿守卫：HTTP 音色对应引擎不存在时 repository 跳过写库，此时回读为 null 则 fail-closed 报错。
 * `cast.role.bind` 沿 `ReadAloudViewModel.bindCastVoice` 只写 cast_characters.voiceId（不走 BookCastStore.updateCharacter 的绑定镜像，见 PR 缺口）。
 * `capsuleStyle.set` 受 doc 入参口径补充可选 `type`（缺省 role，同 `capsuleStyle.get`）；`cloudTts.save` 未给 id 时用 `util.generateRandomUUID(true)` 生成（同上游 Uuid.random().toString()）。
 *
 * ===== 批 4b 写路径 1 点（issue #571）=====
 * | 方法 | 入参 | 出参 | canonical / 上游依据 |
 * |---|---|---|---|
 * | `multitts.import` | `filePath:string` | `object(inserted,skippedExisting,speakerCount,unsupported,unmappedVars)` | `AppModule.multiTtsVoicePackImporter.importFrom(filePath)`（`help/tts/MultiTtsVoicePackImporter.ets:101-145`；落库唯一出口 `HttpTtsRepository.importWithCatalogs`）+ `finally release(filePath)` 清 `cacheDir/multitts-*` 解包临时目录（同 `multitts.inspect` 口径）；上游 Kotlin 无对应面（MultiTTS 为鸿蒙端新增能力，`help/tts/PORTING.md`）；doc 依据 `ui/book/readaloud/multitts/MultiTtsImportScreen.ets:7/:23-24` |
 *
 * 批 4b 口径：`filePath` 原样作 `importFrom(root)` 的 root（zip 路径/uri 或目录 uri，同屏幕与 `multitts.inspect`）；
 * 显式失败（缺文件/未知引擎/无源等 `MultiTtsPackError`，`code` 透传为 arktsCode）走 err 信封；无论成败 finally release 清临时目录；
 * 返回字段即 `MultiTtsImportReport`（unsupported 行同 `multitts.inspect`：engineCode/name/type/reason）；doc 原写的 `{imported,catalogs}` 按实际报告字段校正。
 */
import { AppModule } from '../../di/AppModule';
import { CastCharacter } from '../../data/entities/CastCharacter';
import { RegexCastRule } from '../../data/entities/RegexCastRule';
import { RegexCastGroup } from '../../data/entities/RegexCastGroup';
import { VoiceEffectPreset } from '../../data/entities/VoiceEffectPreset';
import { BgmSceneMark } from '../../data/entities/BgmSceneMark';
import { ReadAloudVoiceEntity } from '../../data/entities/ReadAloudVoiceEntity';
import { CloudTtsEngine, CloudTtsProviderType } from '../../domain/model/readaloud/CloudTtsModels';
import { TtsEngineKind } from '../../domain/model/readaloud/TtsCatalogModels';
import { util } from '@kit.ArkTS';
import { ReadAloudVoiceRepositoryImpl } from '../../data/repository/ReadAloudVoiceRepositoryImpl';
import { RegexCastRuleStore } from '../../help/readaloud/cast/RegexCastRuleStore';
import { VoiceEffectStore } from '../../help/readaloud/effect/VoiceEffectStore';
import { CastCapsuleStyle } from '../../feature/reader/core/cast/CastCapsuleStyle';
import { CastCapsuleStyleStore } from '../../feature/reader/core/cast/CastCapsuleStyleStore';
import { TtsCapability } from '../../help/audio/TtsEnginePort';
import { ReadAloudEngineCatalog, ReadAloudEngineEntry } from '../../help/audio/ReadAloudEngineCatalog';
import { ReadAloud } from '../../model/audio/ReadAloud';
import { ReadAloudDeps } from '../../service/audio/ReadAloudDeps';
import { BookChapter } from '../../data/entities/BookChapter';
import { CastSyntaxStore, Config, ValidationError } from '../../feature/reader/core/cast/CastSyntaxStore';
import { MultiTtsHttpSourceDraft, MultiTtsImportReport, MultiTtsUnsupportedEngine } from '../../model/tts/MultiTtsModels';
import { MultiTtsImportInspection, MultiTtsVoicePackImporter } from '../../help/tts/MultiTtsVoicePackImporter';
import { Logger } from '../../utils/AppLog';
import { asBusMap, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn, arktsCodeOf, errorMessageOf,
  paramBool, paramInt, paramString } from '../BusSpec';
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

// ===== 批 3b：朗读写路径 9 点（见文件头契约表）=====

function boolFieldOf(patch: BusMap, key: string, fallback: boolean): boolean {
  if (!patch.has(key)) {
    return fallback;
  }
  const value: boolean | null = paramBool(patch, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要布尔值');
  }
  return value;
}

function intFieldOf(patch: BusMap, key: string, fallback: number): number {
  if (!patch.has(key)) {
    return fallback;
  }
  const value: number | null = paramInt(patch, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  return value;
}

function stringFieldOf(patch: BusMap, key: string, fallback: string): string {
  if (!patch.has(key)) {
    return fallback;
  }
  const value: string | null = paramString(patch, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要字符串');
  }
  return value;
}

function nullableStringFieldOf(patch: BusMap, key: string, fallback: string | null): string | null {
  if (!patch.has(key)) {
    return fallback;
  }
  const value: Object | null | undefined = patch.get(key);
  if (value === undefined) {
    return fallback;
  }
  if (value === null) {
    return null;
  }
  if (typeof value !== 'string') {
    throw new Error('字段 ' + key + ' 需要字符串或 null');
  }
  return value as string;
}

/** 浮点字段：present 但非有限数字抛错；present 为 null 时按 fallback（bgm volume null = 保留旧值） */
function numberFieldOf(patch: BusMap, key: string, fallback: number): number {
  if (!patch.has(key)) {
    return fallback;
  }
  const value: Object | null | undefined = patch.get(key);
  if (value === undefined || value === null) {
    return fallback;
  }
  if (typeof value !== 'number') {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  const parsed: number = value as number;
  if (!Number.isFinite(parsed)) {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  return parsed;
}

/**
 * readaloud.voice.save（上游 ReadAloudVoiceRepository.kt:40-49 upsertVoice；本端同守卫实现 ReadAloudVoiceRepositoryImpl.ets:69-80）。
 * 既有行取 AppModule.readAloudVoices.getVoice 合并 patch；updatedAt 恒刷新（同 CastVoicePoolScreen.ets:96-110）。
 */
async function runReadAloudVoiceSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap | null = asBusMap(params.get('patch'));
  if (patch === null) {
    throw new Error('readaloud.voice.save 需要 patch 为 Map');
  }
  const id: string = stringFieldOf(patch, 'id', '');
  if (id.length === 0) {
    throw new Error('readaloud.voice.save 需要 patch.id');
  }
  const dao = AppModule.readAloudVoices;
  const existing: ReadAloudVoiceEntity | null = await dao.getVoice(id);
  const voice: ReadAloudVoiceEntity = existing === null ? new ReadAloudVoiceEntity() : existing;
  voice.id = id;
  voice.engineType = stringFieldOf(patch, 'engineType', voice.engineType);
  voice.engineId = stringFieldOf(patch, 'engineId', voice.engineId);
  voice.speakerId = stringFieldOf(patch, 'speakerId', voice.speakerId);
  voice.displayName = stringFieldOf(patch, 'displayName', voice.displayName);
  voice.traitsJson = stringFieldOf(patch, 'traitsJson', voice.traitsJson);
  voice.emotionCatalogJson = stringFieldOf(patch, 'emotionCatalogJson', voice.emotionCatalogJson);
  voice.managedBy = stringFieldOf(patch, 'managedBy', voice.managedBy);
  voice.enabled = boolFieldOf(patch, 'enabled', voice.enabled);
  voice.available = boolFieldOf(patch, 'available', voice.available);
  voice.excluded = boolFieldOf(patch, 'excluded', voice.excluded);
  voice.revision = intFieldOf(patch, 'revision', voice.revision);
  voice.createdAt = intFieldOf(patch, 'createdAt', voice.createdAt);
  voice.updatedAt = Date.now();
  await AppModule.readAloudVoiceRepository.upsertVoice(ReadAloudVoiceRepositoryImpl.toDomain(voice));
  const saved: ReadAloudVoiceEntity | null = await dao.getVoice(id);
  if (saved === null) {
    throw new Error('readaloud.voice.save 未落库：' + id);
  }
  return voiceRow(saved);
}

/** cast.role.bind（ReadAloudViewModel.ets:416-447 bindCastVoice：按 bookUrl 的角色行把 voiceId 改掉；不存在返回 bound=false） */
async function runCastRoleBind(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('cast.role.bind 需要 bookUrl');
  }
  const roleId: string = paramString(params, 'roleId') ?? '';
  if (roleId === '') {
    throw new Error('cast.role.bind 需要 roleId');
  }
  const voiceId: string | null = paramString(params, 'voiceId');
  if (voiceId === null) {
    throw new Error('cast.role.bind 需要 voiceId');
  }
  const rows: CastCharacter[] = await AppModule.castCharacters.getByBook(bookUrl);
  let target: CastCharacter | null = null;
  for (let i = 0; i < rows.length; i++) {
    if (rows[i].id === roleId) {
      target = rows[i];
      break;
    }
  }
  const payload: BusMap = new Map<string, Object | null>();
  if (target === null) {
    payload.set('bound', false);
    return payload;
  }
  target.voiceId = voiceId;
  target.updatedAt = Date.now();
  await AppModule.castCharacters.update(target);
  payload.set('bound', true);
  return payload;
}

function regexCastRuleStoreOf(): RegexCastRuleStore {
  return new RegexCastRuleStore(AppModule.regexCastRules, AppModule.voicePool, AppModule.bgmPool,
    AppModule.readAloudVoices, AppModule.book);
}

/** cast.regex.save（上游 RegexCastRuleStore.kt:112-121；本端既有 RegexCastRuleStore.save；新建 id 缺省/0 时由 insert 发号并返回新行） */
async function runCastRegexSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap | null = asBusMap(params.get('rule'));
  if (patch === null) {
    throw new Error('cast.regex.save 需要 rule 为 Map');
  }
  const store: RegexCastRuleStore = regexCastRuleStoreOf();
  const id: number = intFieldOf(patch, 'id', 0);
  let base: RegexCastRule | null = null;
  const existingIds: Set<number> = new Set<number>();
  if (id !== 0) {
    const all: RegexCastRule[] = await store.all();
    for (let i = 0; i < all.length; i++) {
      if (all[i].id === id) {
        base = all[i];
        break;
      }
    }
    if (base === null) {
      throw new Error('正则角色规则不存在：' + id);
    }
  } else {
    // 新建由 SQLite 发号，保存前先记下已有 id，保存后按新增 id 回读新行（store.save 不回传 rowid）
    const before: RegexCastRule[] = await store.all();
    for (let i = 0; i < before.length; i++) {
      existingIds.add(before[i].id);
    }
  }
  const rule: RegexCastRule = base === null ? new RegexCastRule() : base;
  rule.id = id;
  rule.name = stringFieldOf(patch, 'name', rule.name);
  rule.pattern = stringFieldOf(patch, 'pattern', rule.pattern);
  rule.useRegex = boolFieldOf(patch, 'useRegex', rule.useRegex);
  rule.poolKind = stringFieldOf(patch, 'poolKind', rule.poolKind);
  rule.poolId = stringFieldOf(patch, 'poolId', rule.poolId);
  rule.itemId = stringFieldOf(patch, 'itemId', rule.itemId);
  rule.voiceEffect = stringFieldOf(patch, 'voiceEffect', rule.voiceEffect);
  rule.groupId = stringFieldOf(patch, 'groupId', rule.groupId);
  rule.enabled = boolFieldOf(patch, 'enabled', rule.enabled);
  rule.order = intFieldOf(patch, 'order', rule.order);
  rule.scope = nullableStringFieldOf(patch, 'scope', rule.scope);
  rule.excludeScope = nullableStringFieldOf(patch, 'excludeScope', rule.excludeScope);
  rule.createdAt = intFieldOf(patch, 'createdAt', rule.createdAt);
  rule.updatedAt = intFieldOf(patch, 'updatedAt', rule.updatedAt);
  await store.save(rule);
  const saved: RegexCastRule[] = await store.all();
  if (id === 0) {
    for (let i = 0; i < saved.length; i++) {
      if (!existingIds.has(saved[i].id)) {
        return regexRuleRow(saved[i]);
      }
    }
  } else {
    for (let i = 0; i < saved.length; i++) {
      if (saved[i].id === id) {
        return regexRuleRow(saved[i]);
      }
    }
  }
  throw new Error('cast.regex.save 未落库');
}

/** cast.regex.delete（上游 RegexCastRuleStore.kt:123-125 + RegexCastRuleViewModel.kt:96-100） */
async function runCastRegexDelete(params: BusMap): Promise<BusMap> {
  const id: number | null = paramInt(params, 'id');
  if (id === null) {
    throw new Error('cast.regex.delete 需要 id');
  }
  const store: RegexCastRuleStore = regexCastRuleStoreOf();
  const all: RegexCastRule[] = await store.all();
  let target: RegexCastRule | null = null;
  for (let i = 0; i < all.length; i++) {
    if (all[i].id === id) {
      target = all[i];
      break;
    }
  }
  const payload: BusMap = new Map<string, Object | null>();
  if (target === null) {
    payload.set('removed', 0);
    return payload;
  }
  await store.delete(target);
  payload.set('removed', 1);
  return payload;
}

/** voiceEffect.save（上游 VoiceEffectStore.kt:104-120 + VoiceEffectViewModel.kt:92-104；本端既有 VoiceEffectStore.save） */
async function runVoiceEffectSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap | null = asBusMap(params.get('patch'));
  if (patch === null) {
    throw new Error('voiceEffect.save 需要 patch 为 Map');
  }
  const name: string = stringFieldOf(patch, 'name', '').trim();
  if (name.length === 0) {
    throw new Error('变声器预设名不能为空');
  }
  const dao = AppModule.voiceEffects;
  const existing: VoiceEffectPreset | null = await dao.getOne(name);
  const preset: VoiceEffectPreset = existing === null ? new VoiceEffectPreset() : existing;
  preset.name = name;
  preset.pitch = numberFieldOf(patch, 'pitch', preset.pitch);
  preset.speed = numberFieldOf(patch, 'speed', preset.speed);
  preset.reverbPreset = intFieldOf(patch, 'reverbPreset', preset.reverbPreset);
  preset.metal = boolFieldOf(patch, 'metal', preset.metal);
  preset.enabled = boolFieldOf(patch, 'enabled', preset.enabled);
  preset.order = intFieldOf(patch, 'order', preset.order);
  preset.builtin = boolFieldOf(patch, 'builtin', preset.builtin);
  preset.createdAt = intFieldOf(patch, 'createdAt', preset.createdAt);
  const store: VoiceEffectStore = new VoiceEffectStore(AppModule.voiceEffects, AppModule.castCharacters);
  await store.save(preset);
  const saved: VoiceEffectPreset | null = await dao.getOne(name);
  if (saved === null) {
    throw new Error('voiceEffect.save 未落库：' + name);
  }
  return voiceEffectRow(saved);
}

/** bgmScene.save（上游 BgmSceneStore.kt:117-141 put；BgmSceneStore 依赖端口未接线，直接落既有 DAO 同语义） */
async function runBgmSceneSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap | null = asBusMap(params.get('patch'));
  if (patch === null) {
    throw new Error('bgmScene.save 需要 patch 为 Map');
  }
  const bookUrl: string = stringFieldOf(patch, 'bookUrl', '');
  if (bookUrl.trim().length === 0) {
    throw new Error('bgmScene.save 需要 bookUrl');
  }
  const chapterIndex: number = intFieldOf(patch, 'chapterIndex', -1);
  if (chapterIndex < 0) {
    throw new Error('bgmScene.save 需要 chapterIndex');
  }
  const ordinal: number = intFieldOf(patch, 'paragraphOrdinal', -1);
  if (ordinal < 0) {
    throw new Error('bgmScene.save 需要 paragraphOrdinal');
  }
  const dao = AppModule.bgmScenes;
  const rows: BgmSceneMark[] = await dao.getChapter(bookUrl, chapterIndex);
  let existing: BgmSceneMark | null = null;
  for (let i = 0; i < rows.length; i++) {
    if (rows[i].paragraphOrdinal === ordinal) {
      existing = rows[i];
      break;
    }
  }
  const poolName: string = stringFieldOf(patch, 'poolName',
    existing === null ? '' : existing.poolName).trim();
  const trackName: string = stringFieldOf(patch, 'trackName',
    existing === null ? '' : existing.trackName).trim();
  const volume: number = numberFieldOf(patch, 'volume', existing === null ? 1 : existing.volume);
  const enabled: boolean = boolFieldOf(patch, 'enabled', true);
  const now: number = Date.now();
  const mark: BgmSceneMark = new BgmSceneMark();
  mark.bookUrl = bookUrl;
  mark.chapterIndex = chapterIndex;
  mark.paragraphOrdinal = ordinal;
  mark.poolName = poolName;
  mark.trackName = trackName;
  mark.enabled = enabled;
  mark.volume = Math.min(Math.max(volume, 0), 1);
  mark.createdAt = intFieldOf(patch, 'createdAt', now);
  mark.updatedAt = now;
  await dao.put(mark);
  return bgmSceneRow(mark);
}

/** capsuleStyle.set（上游 CastCapsuleStyleStore.kt:72-77 + CastCapsuleStyleScreen.kt:130-133） */
async function runCapsuleStyleSet(params: BusMap): Promise<BusMap> {
  const requested: string = paramString(params, 'type') ?? CastCapsuleStyleStore.ROLE;
  if (CastCapsuleStyleStore.TYPES.indexOf(requested) < 0) {
    throw new Error('capsuleStyle.set 未知 type（应为 role/placeholder/bgm）：' + requested);
  }
  const patch: BusMap | null = asBusMap(params.get('patch'));
  if (patch === null) {
    throw new Error('capsuleStyle.set 需要 patch 为 Map');
  }
  const next: CastCapsuleStyle = CastCapsuleStyleStore.raw(requested).clone();
  next.cornerRadius = intFieldOf(patch, 'cornerRadius', next.cornerRadius);
  next.bgColor = intFieldOf(patch, 'bgColor', next.bgColor);
  next.bgColorNight = intFieldOf(patch, 'bgColorNight', next.bgColorNight);
  next.bgImage = stringFieldOf(patch, 'bgImage', next.bgImage);
  next.bgImageNight = stringFieldOf(patch, 'bgImageNight', next.bgImageNight);
  next.avatarRadius = intFieldOf(patch, 'avatarRadius', next.avatarRadius);
  next.avatarScale = intFieldOf(patch, 'avatarScale', next.avatarScale);
  next.avatarDx = numberFieldOf(patch, 'avatarDx', next.avatarDx);
  next.avatarDy = numberFieldOf(patch, 'avatarDy', next.avatarDy);
  next.showAvatar = boolFieldOf(patch, 'showAvatar', next.showAvatar);
  next.showName = boolFieldOf(patch, 'showName', next.showName);
  next.showPool = boolFieldOf(patch, 'showPool', next.showPool);
  await CastCapsuleStyleStore.set(requested, next);
  return capsuleStyleRow(CastCapsuleStyleStore.raw(requested));
}

/** cloudTts.save（上游 CloudTtsViewModel.kt:527-532 saveEngine + :649-681 buildEngine；canonical CloudTtsEngineRepository） */
async function runCloudTtsSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap | null = asBusMap(params.get('patch'));
  if (patch === null) {
    throw new Error('cloudTts.save 需要 patch 为 Map');
  }
  const repo = AppModule.cloudTtsEngineRepository;
  const idParam: string = stringFieldOf(patch, 'id', '');
  let existing: CloudTtsEngine | null = null;
  if (idParam.length > 0) {
    existing = await repo.get(idParam);
  }
  const now: number = Date.now();
  const id: string = existing !== null ? existing.id
    : (idParam.length > 0 ? idParam : util.generateRandomUUID(true));
  const provider: string = stringFieldOf(patch, 'provider', existing === null ? '' : existing.provider);
  if (CloudTtsProviderType.values().indexOf(provider) < 0) {
    throw new Error('cloudTts.save 需要合法 provider：' + provider);
  }
  const name: string = stringFieldOf(patch, 'name', existing === null ? '' : existing.name).trim();
  if (name.length === 0) {
    throw new Error('云端 TTS 引擎名称不能为空');
  }
  const baseUrl: string = stringFieldOf(patch, 'baseUrl', existing === null ? '' : existing.baseUrl).trim();
  const apiKey: string = stringFieldOf(patch, 'apiKey', existing === null ? '' : existing.apiKey).trim();
  if (apiKey.length === 0) {
    throw new Error('云端 TTS API Key 不能为空');
  }
  const secretKey: string = stringFieldOf(patch, 'secretKey',
    existing === null ? '' : existing.secretKey).trim();
  if (provider === CloudTtsProviderType.AwsPolly && secretKey.length === 0) {
    throw new Error('AWS Polly 需要 Secret Key');
  }
  const region: string = stringFieldOf(patch, 'region', existing === null ? '' : existing.region).trim();
  if ((provider === CloudTtsProviderType.AzureSpeech || provider === CloudTtsProviderType.AwsPolly)
    && region.length === 0 && baseUrl.length === 0) {
    throw new Error('Azure Speech / AWS Polly 需要 region 或 baseUrl');
  }
  const appId: string = stringFieldOf(patch, 'appId', existing === null ? '' : existing.appId).trim();
  if (provider === CloudTtsProviderType.Volcengine && appId.length === 0) {
    throw new Error('火山引擎需要 appId');
  }
  const model: string = stringFieldOf(patch, 'model', existing === null ? '' : existing.model).trim();
  let optionsJson: string = stringFieldOf(patch, 'optionsJson',
    existing === null ? '{}' : existing.optionsJson).trim();
  if (optionsJson.length === 0) {
    optionsJson = '{}';
  }
  const enabled: boolean = boolFieldOf(patch, 'enabled', existing === null ? true : existing.enabled);
  const createdAt: number = intFieldOf(patch, 'createdAt', existing === null ? now : existing.createdAt);
  const engine: CloudTtsEngine = new CloudTtsEngine(id, name, provider, baseUrl, apiKey, secretKey,
    region, appId, model, optionsJson, enabled, createdAt, now);
  await repo.upsert(engine);
  return cloudTtsRow(engine);
}

/** cloudTts.delete（上游 CloudTtsViewModel.kt:1156-1163：先删该引擎全部音色 → 删引擎；默认引擎重置见 PR 缺口） */
async function runCloudTtsDelete(params: BusMap): Promise<BusMap> {
  const id: string = paramString(params, 'id') ?? '';
  if (id === '') {
    throw new Error('cloudTts.delete 需要 id');
  }
  const voices: ReadAloudVoiceEntity[] = await AppModule.readAloudVoices.getVoices();
  for (let i = 0; i < voices.length; i++) {
    if (voices[i].engineId === id) {
      await AppModule.readAloudVoices.deleteVoice(voices[i]);
    }
  }
  const repo = AppModule.cloudTtsEngineRepository;
  const engine: CloudTtsEngine | null = await repo.get(id);
  const payload: BusMap = new Map<string, Object | null>();
  if (engine === null) {
    payload.set('removed', 0);
    return payload;
  }
  await repo.delete(engine);
  payload.set('removed', 1);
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

// ===== 批 4b：multitts.import（落库 + release 清理）=====

async function runMultiTtsImport(params: BusMap): Promise<BusMap> {
  const filePath: string = paramString(params, 'filePath') ?? '';
  if (filePath === '') {
    throw new Error('multitts.import 需要 filePath');
  }
  const importer: MultiTtsVoicePackImporter = AppModule.multiTtsVoicePackImporter;
  try {
    const report: MultiTtsImportReport = await importer.importFrom(filePath);
    const payload: BusMap = new Map<string, Object | null>();
    payload.set('inserted', report.inserted);
    payload.set('skippedExisting', report.skippedExisting);
    payload.set('speakerCount', report.speakerCount);
    const unsupported: Array<Object> = [];
    for (let i = 0; i < report.unsupported.length; i++) {
      unsupported.push(multiTtsUnsupportedRow(report.unsupported[i]));
    }
    payload.set('unsupported', unsupported);
    payload.set('unmappedVars', report.unmappedVars);
    return payload;
  } finally {
    try {
      await importer.release(filePath);
    } catch (releaseError) {
      Logger.warn('multitts.import release failed: ' + (releaseError as Error).message);
    }
  }
}

class MultiTtsImportHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runMultiTtsImport(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class AudioPlaylistGetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runAudioPlaylistGet(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class VoiceSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('patch')) === null) {
      err('BUS_BAD_REQUEST', 'readaloud.voice.save 需要 patch 为 Map', null);
      return;
    }
    runReadAloudVoiceSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CastRoleBindHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCastRoleBind(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CastRegexSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('rule')) === null) {
      err('BUS_BAD_REQUEST', 'cast.regex.save 需要 rule 为 Map', null);
      return;
    }
    runCastRegexSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CastRegexDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCastRegexDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class VoiceEffectSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('patch')) === null) {
      err('BUS_BAD_REQUEST', 'voiceEffect.save 需要 patch 为 Map', null);
      return;
    }
    runVoiceEffectSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class BgmSceneSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('patch')) === null) {
      err('BUS_BAD_REQUEST', 'bgmScene.save 需要 patch 为 Map', null);
      return;
    }
    runBgmSceneSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CapsuleStyleSetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('patch')) === null) {
      err('BUS_BAD_REQUEST', 'capsuleStyle.set 需要 patch 为 Map', null);
      return;
    }
    runCapsuleStyleSet(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CloudTtsSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('patch')) === null) {
      err('BUS_BAD_REQUEST', 'cloudTts.save 需要 patch 为 Map', null);
      return;
    }
    runCloudTtsSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CloudTtsDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCloudTtsDelete(params).then((payload: BusMap): void => { ok(payload); })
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
    { name: 'multitts.import', params: 'filePath:string', returns: 'object(inserted,skippedExisting,speakerCount,unsupported,unmappedVars)', handler: new MultiTtsImportHandler() },
    { name: 'audio.playlist.get', params: 'bookUrl:string', returns: 'object(chapters,urls)', handler: new AudioPlaylistGetHandler() },
    { name: 'readaloud.voice.save', params: 'patch:object', returns: 'ReadAloudVoice', handler: new VoiceSaveHandler() },
    { name: 'cast.role.bind', params: 'bookUrl:string, roleId:string, voiceId:string', returns: 'object(bound)', handler: new CastRoleBindHandler() },
    { name: 'cast.regex.save', params: 'rule:object', returns: 'RegexCastRule', handler: new CastRegexSaveHandler() },
    { name: 'cast.regex.delete', params: 'id:int', returns: 'object(removed)', handler: new CastRegexDeleteHandler() },
    { name: 'voiceEffect.save', params: 'patch:object', returns: 'VoiceEffectPreset', handler: new VoiceEffectSaveHandler() },
    { name: 'bgmScene.save', params: 'patch:object', returns: 'BgmSceneMark', handler: new BgmSceneSaveHandler() },
    { name: 'capsuleStyle.set', params: 'type:string?, patch:object', returns: 'CastCapsuleStyle', handler: new CapsuleStyleSetHandler() },
    { name: 'cloudTts.save', params: 'patch:object', returns: 'CloudTtsEngine', handler: new CloudTtsSaveHandler() },
    { name: 'cloudTts.delete', params: 'id:string', returns: 'object(removed)', handler: new CloudTtsDeleteHandler() }
  ];
}
