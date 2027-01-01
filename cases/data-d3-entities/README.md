# data-d3-entities —— data 层批 D3：实体收口 5 件（对账 + 补缺 + golden）

来源：任务卡 #697（承接侦察 #679 `.tmp-work/data-inventory.md` D3 批）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
产品基线 `origin/main` `5881d3d`（2027-01-02）。上游前缀 `app/src/main/java/io/legado/app/`，产品前缀 `entry/src/main/ets/`。

## 裁定与对账结论

- 4 个上游合并实体文件已在 `data/entities/` 拆为 16 个同名 `.ets`（`BgmPoolEntities.kt`→4、`BookKnowledge.kt`→5、`ReadAloudSpeech.kt`→4、`VoicePoolEntities.kt`→3）；
  类名逐字保留，字段名/声明顺序/默认值/可空性/表名/主键/索引/defaultValue 与上游及 `data/AppDatabaseSchema.ets` 对齐；无内联副本需要删除（16 个类名全仓各 1 处声明）。
- 补齐 `BookKnowledge` 三处 companion 常量（`BookCharacterProfile` 22 个、`BookKnowledgeEntry` 8 个、`BookOutlineNode` 5 个），
  并把 `BookCharacterEvent` / `BookCharacterRelation` / `BookKnowledgeEntry` / `BookOutlineNode` 的默认值改回引用 `BookCharacterProfile.SOURCE_USER` / `STATUS_ACTIVE`（与上游默认表达式一致）。
- `LocalPreferences.kt`：48 键仍由 `constant/LocalPreferenceKeys.ets` 承载（键名/值 48/48，生成器 `help/config/verify/gen-settings.mjs`）；
  新增 B 档替身 `data/local/preferences/LocalPreferences.ets` 承载 `Context.localDataStore`（`name = local_ui_status` 的快照视图，底层复用统一 `AppConfigStore`/`ConfigPrefs`，不新建第二个 Preferences 文件）。
- `data/SettingsRepository.ets` 的 `rawValue` 改经 `localDataStore(...).get(key)` 读取同一生效快照（行为不变，替身进入产品可达图）。

## 证据边界

- golden 由闭包内上游 Kotlin 真身 5 文件经 kotlinc 编译执行产出（5 场景 / 84 项）；边界 stub 只经 `manual-extractions.json` 注入：
  `androidx.room` 注解（`cases/_shared-stubs/room/Annotations.kt` 共享真身；本批补 `@Index.unique` 可选参数后），
  `android.content.Context`、`androidx.datastore.core.DataStore`、`androidx.datastore.preferences.core.Preferences/Key`、
  `androidx.datastore.preferences.preferencesDataStore`（case-local `stubs/*.kt`，只让 `LocalPreferences.kt` 可编译并让 harness 读取 delegate name）。
- 重放跑产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`），覆盖 16 实体 + `LocalPreferences.ets` + 其依赖 `ConfigPrefs.ets` / `LocalPreferenceKeys.ets` 真身，无 case 侧替身。
  证明的是产品 ETS 语义与本案 stub 边界语义一致，**不是** ArkTS 运行时等价，也**不等于**原 Android 实现等价，不代表真实 Room / DataStore / DAO 层等价。
- 替身可证范围：实体字段名/顺序/默认值/显式赋值往返；3 个 companion 常量值与列表顺序；`LocalPreferencesKeys` 48 键名与字符串值；`localDataStore` 名 `local_ui_status`。
- 替身失效范围：(1) `LocalPreferencesKeys` 键在 golden 里只断言**键名/字符串值**，上游 `Preferences.Key<T>` 的泛型类型（boolean/int/long/float/string）未编码进产品 `LocalPreferenceKeys.ets`（产品按调用点 typed 方法取值），类型对照见下表；
  (2) `LocalDataStore` 无独立 `local_ui_status` 持久文件、无 `DataStore.data` Flow/协程扩展、无 `LocalUiStatusMigration`（产品 `SettingsRepository.ets` 明示未移植迁移器）；
  (3) Room `@Entity/@Index/@PrimaryKey/@ColumnInfo` 仅用于编译，未运行时反射校验；表结构对照为静态对账（见下表），未在 SQLite 实建表；
  (4) `BookCharacterProfile` 等常量被域层字面量副本引用（如 `domain/model/readaloud/VoicePool.ets`、`domain/usecase/*`，写域外）未在本 PR 收口。

## 范围（上游 5 文件 / 616 split 行）

| # | 上游（`data/**`） | 行 split/wc | 产品落点 | 证据 |
|---|---|---|---|---|
| 1 | `entities/BgmPoolEntities.kt` | 117/116 | `data/entities/{BgmPoolGroupEntity,BgmPoolEntity,BgmPoolMember,BgmTrackEntity}.ets` | s01 8 项 |
| 2 | `entities/BookKnowledge.kt` | 194/193 | `data/entities/{BookCharacterProfile,BookCharacterEvent,BookCharacterRelation,BookKnowledgeEntry,BookOutlineNode}.ets` | s02 13 项（含 3 companion） |
| 3 | `entities/ReadAloudSpeech.kt` | 130/129 | `data/entities/{ReadAloudVoiceEntity,BookVoiceBindingEntity,ChapterSpeechAnalysisEntity,ChapterSpeechSegmentEntity}.ets` | s03 8 项 |
| 4 | `entities/VoicePoolEntities.kt` | 95/94 | `data/entities/{VoicePoolGroupEntity,VoicePoolEntity,VoicePoolMember}.ets` | s04 6 项 |
| 5 | `local/preferences/LocalPreferences.kt` | 80/79 | `constant/LocalPreferenceKeys.ets`（48 键）+ `data/local/preferences/LocalPreferences.ets`（`localDataStore` 替身 + `LOCAL_UI_STATUS_DATASTORE_NAME`） | s05 49 项（48 键 + 1 name） |

### Room 表结构静态对账（16 实体 / 16 表，`AppDatabaseSchema.ets`）

| 实体 | tableName | 主键 | 索引（unique 已核对） |
|---|---|---|---|
| BgmPoolGroupEntity | bgm_pool_groups | id | parentId；UNIQUE(parentId,name) |
| BgmPoolEntity | bgm_pools | id | UNIQUE(name)；groupId+order |
| BgmPoolMember | bgm_pool_members | poolId+trackId | trackId；poolId |
| BgmTrackEntity | bgm_tracks | id | UNIQUE(name) |
| VoicePoolGroupEntity | voice_pool_groups | id | parentId；UNIQUE(parentId,name) |
| VoicePoolEntity | voice_pools | id | UNIQUE(name)；groupId+order；groupName+name |
| VoicePoolMember | voice_pool_members | poolId+voiceId | voiceId；poolId |
| ReadAloudVoiceEntity | read_aloud_voices | id | UNIQUE(engineType,engineId,speakerId)；enabled+displayName |
| BookVoiceBindingEntity | book_voice_bindings | bookUrl+subjectType+subjectId | bookUrl+subjectType；voiceId |
| ChapterSpeechAnalysisEntity | chapter_speech_analysis | id | UNIQUE(bookUrl,chapterIndex,contentHash,resolverVersion)；bookUrl+chapterIndex+updatedAt |
| ChapterSpeechSegmentEntity | chapter_speech_segments | id | UNIQUE(analysisId,paragraphIndex,start,end)；bookUrl+chapterIndex+paragraphIndex；characterId |
| BookCharacterProfile | book_character_profiles | id | UNIQUE(bookUrl,name)；bookUrl+updatedAt |
| BookCharacterEvent | book_character_events | id | bookUrl+characterId+chapterIndex；bookUrl+chapterIndex |
| BookCharacterRelation | book_character_relations | id | UNIQUE(bookUrl,fromCharacterId,toCharacterId)；bookUrl+fromCharacterId；bookUrl+toCharacterId |
| BookKnowledgeEntry | book_knowledge_entries | id | bookUrl+type+priority；bookUrl+title |
| BookOutlineNode | book_outline_nodes | id | bookUrl+nodeType+startChapterIndex+endChapterIndex；bookUrl+parentId+order |

列 defaultValue 也逐项核对：如 `voiceGender`/`voiceAgeBand` DEFAULT `'unknown'`、`BgmTrackEntity.volume` DEFAULT `1.0`、
`ReadAloudVoiceEntity` 的 `engineId/speakerId=''`、`traitsJson/emotionCatalogJson='[]'`、`managedBy='user'`、`enabled/available=1`、`excluded/revision=0`，
`BookVoiceBindingEntity` 的 `locked=0/source='user'/confidence=1`，`ChapterSpeechAnalysisEntity` 的 `status='pending'`，
`ChapterSpeechSegmentEntity` 的 `confidence=0/userLocked=0`，`BookKnowledgeEntry`/`BookOutlineNode` 无额外列默认值等均与上游注解一致。

## 场景表（5 场景 / 84 项）

| 场景 | 项数 | 断言 |
|---|---|---|
| s01_bgm_pool_entities | 8 | 4 实体 `defaults`（含时间戳归一 `now`）/`full`（全部字段显式赋值） |
| s02_book_knowledge | 13 | 5 实体 `defaults`/`full` + `BookCharacterProfile`/`BookKnowledgeEntry`/`BookOutlineNode` companion 常量值与列表顺序 |
| s03_readaloud_speech | 8 | 4 实体 `defaults`/`full` |
| s04_voice_pool_entities | 6 | 3 实体 `defaults`/`full` |
| s05_local_preferences | 49 | 48 键名/值（按声明顺序 `key[00]`..`key[47]`）+ `localDataStore|name=local_ui_status`；产品侧另断言 `LocalDataStore.snapshot()/get()` 语义 |

`defaults` 的 Kotlin 参数 = 上游必填字段的空占位（`""`/`0`），与产品类字段默认值逐项对拍；`full` 使用非空/非零显式值（含 nullable 字段非 null），
时间戳显式值用 `1001`/`2002`，默认时间戳统一归一到 `now`（阈值 `> 10^12`）。

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/data-d3-entities --refs .tmp-work/refs --json --timeout 180000

# 单步（在仓根执行）
node cases/data-d3-entities/src/prepare.mjs --refs .tmp-work/refs
node --experimental-strip-types cases/data-d3-entities/src/scenarios.ts
apk2hap verify-fidelity --golden cases/data-d3-entities/golden.json --actual out/case/data-d3-entities/actual.json --json
node scripts/gate-harmony-slice.mjs --no-cache
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=84`；`apk2hap case` 三 stage PASS。

golden 生成（开发期一次性；随后冻结入库）：

```bash
apk2hap gen-golden --lang jvm --src .tmp-work/refs/data-d3-entities/closure --main .tmp-work/refs/data-d3-entities/closure/Main.kt \
  --manual-extractions cases/data-d3-entities/manual-extractions.json --out out/case/data-d3-entities/golden --json
```

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/data-d3-entities/golden.json` | `eff8e2163f9d6f587566c6addd8af1b8025cc67aa405aaf1bda86d619a6dd6cb` |
| `cases/data-d3-entities/actual.json` | `3e2676a1b18113591526eea05699d6080e68e4c8c72fd8bcefdc62d6fc1b6511` |
| `cases/data-d3-entities/harness/Main.kt` | `1fd7286f719190a9f8bc603202a1ffdd9b5e12a9f4fcc78a076fcef386cce17b` |
| `cases/data-d3-entities/manual-extractions.json` | `05c078a123ec19e1a8cd4ed51e78797d5a83d96340babcba58aecb872e4dec40` |
| `cases/data-d3-entities/src/prepare.mjs` | `eb0903e4a2aafc2a873de98a250d765dcbbfbba59e1b9581dd558fe3ffb7bb21` |
| `cases/data-d3-entities/src/scenarios.ts` | `43fa97fc0f7a83f36447903e96a34c3caa722300af25aefb7992cb621b297f0a` |
| `cases/data-d3-entities/case.json` | `ca64ecb600ef5d2185610ceb47febd46631c52d18505d22136bf79792e5899ac` |
| `entry/src/main/ets/data/entities/BookCharacterProfile.ets` | `34b20d28300476dd091713b65a21d6b203230e828f88e19d8f9d7bbaee7292a4` |
| `entry/src/main/ets/data/entities/BookCharacterEvent.ets` | `e6679c56cb5c176ed7639a68d190e0c97de48da74f1e003cf52d70ff5e7a52d4` |
| `entry/src/main/ets/data/entities/BookCharacterRelation.ets` | `a09792d2667e87c18e6fd7f4f889920ca7209462e42c896380cd1400fe8209ef` |
| `entry/src/main/ets/data/entities/BookKnowledgeEntry.ets` | `b3411912c9391e6e2b29e865beb37d4d3876f4e3a6bc37285a3849899d44694a` |
| `entry/src/main/ets/data/entities/BookOutlineNode.ets` | `576b1a05248fd9bb613458d08892721ad0739f186376c421f2e85f26d886f268` |
| `entry/src/main/ets/data/local/preferences/LocalPreferences.ets` | `a0aabd3ff28b6d38365686e8c89d9fd396b4dd681fb7ddc53902dae0b94dd8c7` |

## 转写面（重要）

- 5 个上游文件全部落盘：16 个实体各自同名 `.ets`（与既有文件位置一致，未改名）；`LocalPreferences.kt` 的 48 键在 `constant/LocalPreferenceKeys.ets`（既有文件），
  `localDataStore` 扩展为 B 档替身 `data/local/preferences/LocalPreferences.ets`（本批新增）。无未转文件。
- `cases/_shared-stubs/room/Annotations.kt` 追加 `@Index.unique` 可选参数（`unique=true` 为上游实体用法；默认 false，既有 case 源码兼容）；README sha 已刷新。
- 受影响既有 case 的 `BookCharacterProfile.ets` 钉同步：新增钉 5 条（`readaloud-ai-cast-usecase` / `readaloud-b0-b1` / `readaloud-cast-misc` / `readaloud-cast-store` / `readaloud-voice-pool-store`），刷新钉 1 条（`readaloud-local-resolver`）；6 个 case 已复跑 PASS（各 3 stage）。
- 写域外未改：`data/AppDatabaseSchema.ets` 未动（静态对账一致；如需把表结构纳入自动 golden，另开卡把 Room 注解保留改为运行时反射）。

## 未验证风险

1. golden 只证明产品 ETS 语义与本案 stub 边界语义一致；未在本卡跑 ArkTS 编译/可达性/设备（由 Lead 统一跑整树构建）。
2. Room schema 为静态对账，未在 SQLite 实建表；`@ColumnInfo` 的 defaultValue 字符串转义未跑 Room 真实 schema 校验。
3. `LocalPreferencesKeys` 的键类型（boolean/int/long/float/string）未在产品类中编码；产品按调用点 typed 方法读写，类型差异不会被本 case 捕获。
4. `LocalDataStore` 为快照视图替身，不实现 DataStore 的 Flow/协程/原子 edit/独立文件名语义；真实持久化仍归 `AppConfigStoreDaoImpl`（Preferences 单文件 `legado_settings`）。
5. 域层既有常量字面量副本（如 `domain/model/readaloud/VoicePool.ets`、`domain/usecase/*`）在写域外未收口。
