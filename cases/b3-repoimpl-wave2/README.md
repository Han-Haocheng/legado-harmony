# b3-repoimpl-wave2

RepositoryImpl 口径 B 第三波第二批（Goal #162，B3 数据面收尾 3 接口）。被测对象：3 个 Impl 真身（产品 .ets 复制为 .ts 在 Node 直跑），12 场景上游语义硬断言。

## 逐接口 pin → 落点

| 上游（data/repository/*.kt，pin 2e2c63c3） | 本端落点（entry/src/main/ets/data/repository/） | 方法数 | 口径 |
|---|---|---|---|
| BookGroupMutationRepository.kt（123 行，实现 BookGroupMutationGateway） | BookGroupMutationRepository.ets（接口化）+ BookGroupMutationRepositoryImpl.ets | 5 | 1:1+golden（缓存/分组族，不豁免） |
| BookImportRepository.kt（53 行） | BookImportRepository.ets（接口化）+ BookImportRepositoryImpl.ets | 3 | 数据格式兼容豁免评估：本端为纯自实现（Room invalidationTrackerFlow → Promise 一次性读、事务缺口 TODO），无 kit/三方替代，按 1:1+golden 收口；豁免条款未触发，故无 C 类 kit 登记 |
| BookExportSettingsRepository.kt（59 行，实现 BookExportSettingsGateway） | BookExportSettingsRepository.ets（接口化）+ BookExportSettingsRepositoryImpl.ets | 4（currentSettings/settings/update/subscribe） | 同上：纯自实现（AppConfigStore 端口聚合），豁免条款未触发，按 1:1+golden 收口 |

## 场景表（12）

| # | 场景 | 断言 |
|---|---|---|
| 01 | GroupMutation addGroup 建组+规则 | 组入表 + 同名规则入库（上游 :33-56 顺序）+ 事务读数 begin=1/commit=1/applier=1 |
| 02 | GroupMutation 非法正则抛出 | new RegExp('[') 抛出（上游 Regex 等价）+ begin=1（正则校验在事务外未开事务） |
| 03 | GroupMutation saveGroup 改组 | groupName 更新 + saveGroup 双 null 不调 applier（commit=2/applier=1） |
| 04 | GroupMutation saveTagGroupRule upsert | 等价规则 update / 新规则 insert（commit=3/applier=2） |
| 05 | GroupMutation deleteGroup 先删规则再迁移书再删组 | 组+规则删除；ruleIdToDelete 非空 applier 仍调（commit=4/applier=3）、组不存在提前返回=空提交（commit=5）、deleteGroup 不调 applier（commit=6/applier=3） |
| 13 | GroupMutation 事务中途失败回滚（#541） | update 抛错 → rollbackCount=1 + 锚组已提交名保留（「中途失败回滚」替身计数证据） |
| 14 | GroupMutation deleteTagGroupRule 事务内 applier（#541） | applierDelta=1（无条件调，上游 :75-79）；计数绝对值随场景序漂移，只断言增量 |
| 06 | Import flowLocalBooks 一次性读取 | 1 本（invalidationTrackerFlow 降级 TODO） |
| 07 | Import findByFileName 命中与未命中 | hit/null |
| 08 | Import findAndRebind 换主键重绑 | bookUrl 换 + latestChapterTime=0 + delByBook/replace 序 |
| 09 | Import findAndRebind 同路径直接返回 | 同 bookUrl 返回原书（不重绑） |
| 10 | ExportSettings currentSettings/settings 现算 | settings 与 currentSettings 同读数 |
| 11 | ExportSettings update 读改写落盘 | read→transform→toPrefMap→persist 链 |
| 12 | ExportSettings subscribe/退订 | 订阅收到变更、退订后不再收到 |

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256（前 16 位，复算命令 sha256sum） |
|---|---|
| cases/b3-repoimpl-wave2/case.json | f880cafc014ab4be |
| cases/b3-repoimpl-wave2/src/prepare.mjs | 7437c3027e9b4189 |
| cases/b3-repoimpl-wave2/src/scenarios.ts | 447b5287ec89990a |
| cases/b3-repoimpl-wave2/golden.json | 21ad73c73710ea6d |

## 证据边界（替身可证/失效范围）

- **@kit.CoreFileKit 替身**：内存文件系统（BookHelp.updateCacheFolder 走 sink 注入空实现——BookHelp.setSink 的注入点在 AppModule，case 内不注入，findAndRebind 的缓存目录迁移不在断言内；迁移主体 bookUrl/latestChapterTime/delByBook/replace 顺序已断言）。
- **DAO 替身**：BookDao/BookGroupDao/TagGroupRuleDao/BookChapterDao 按 fakeDao 调用日志承载调用序断言；SQL 口径证据在各自 DAO case（不在本 case 重复）。
- **TagGroupRuleApplier**：applyInCurrentTransaction 已转写（#541）；场景用登记型替身（applierLog）断言调用次数与时机（事务内/外、条件触发）。
- **AppConfigStore**：真身复制 + 内存 ConfigPrefStore（loadAll/persist 合同同形）；pending overlay/落盘确认语义由 config 面 case 承载，本 case 只断言 read→transform→toPrefMap→persist 链与订阅面。
- **实体**：Book/BookGroup/TagGroupRule 用真身类（addGroup 构造实例、Book.copyOf 迁移重绑）；BookChapter 仅类型面。
- **AppDatabase 事务替身（#541，非真身）**：真身 AppDatabase.ets 依赖 @kit.AbilityKit/@kit.ArkData，Node 语料无法承载，prepare 写入同 API 面替身（`entry/src/main/ets/data/AppDatabase.ts`，init/getStore 空转，withTransaction 语义与真身 :363-381 同形：正常 commit / 抛错 rollBack 重抛 / 嵌套复用外层）+ begin/commit/rollback 计数。
  可证范围：五方法全部走 withTransaction 入口、applier 事务内调用时机与条件、正则校验在事务外、抛错路径 rollBack 后重抛（场景 13 计数 rollbacks=1）。
  替身失效范围：Map 假 DAO 无真事务性，场景 13 的「已提交状态保留」是替身计数 + 结构同形的证明，不能证明 RDB 真库回滚；真库原子性由 AppDatabase 真身（RdbStore.beginTransaction/commit/rollBack，case read-record-repository-delete 同款替身口径）承载，不在本 case 断言。BookImport 的 runInTransaction 缺口不在本卡（见 06 场景与 BookImportRepositoryImpl）。

## 数据格式兼容豁免条款评估（PIPELINE.md @ dcae699 新节）

- BookImport / BookExportSettings 两项按条款评估：**未触发**——本端两条都是纯自实现（无 kit/成熟三方包替代），
  输入/输出/持久化互操作与上游同构（书籍表迁移重绑 / settings 11 键读写），故按 1:1+golden 收口；
  docs/known-deviations.md 无新增 C 类 kit 登记（改前读骨架确认无对应分节）。
- BookGroupMutation 属缓存/分组族不豁免，1:1+golden（同上）。

## 复现

```bash
apk2hap case --case cases/b3-repoimpl-wave2 --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case b3-repoimpl-wave2 --json
node scripts/check-no-dup.mjs
```
