# 与上游同步

本仓（`legado-harmony`）是鸿蒙移植的**独立仓**；上游 Android 源码是外部依赖（`UPSTREAM.lock` pin +
`APK2HAP_UPSTREAM_ROOT` 定位），本仓不改上游任何文件。

## 1. 为什么这样放

- 不再把上游 `git merge` 进本仓：上游与鸿蒙端分仓，天然不会冲突
- 上游的 `harmony/` 子树已于 2026-11-29 抽成本仓，`scripts/upstream-changed.sh` 与 `scripts/select-tests.mjs`
  默认把它排除在「上游改动」之外
- 上游功能演进不会挡住鸿蒙端，鸿蒙端也不必等上游改构建
- 分支 `harmony/ohos7` 从 `main` 拉出，可随时 rebase

## 2. "跟随上游"分三层，只有前两层能自动

| 层 | 内容 | 自动化 | 做法 |
| --- | --- | --- | --- |
| ① 仓库 | 上游 Android 提交合进本分支 | ✅ | `scripts/sync-upstream.sh --merge`，或 CI 定时执行 |
| ② 资产 | 书源、TXT 目录规则、主题、背景、字体 | ✅ 可脚本化 | 上游 `app/src/main/assets/` → 鸿蒙 `resources/rawfile/`（当前尚未接入消费方，接入时再启用同步脚本） |
| ③ 代码 | Kotlin/Compose → ArkTS | ❌ 不可能自动 | 按下面映射表人工移植，每次同步按清单核对 |

代码层无法自动的原因：HAP 跑的是 ArkCompiler 字节码（`ets/modules.abc`），Android 跑 ART；两套运行时、两套 UI 框架、两套平台 API，没有转换器。

## 3. 上游 → 鸿蒙 映射表

| 上游（Android/Kotlin） | 鸿蒙（ArkTS） | 状态 |
| --- | --- | --- |
| `data/entities/Book.kt` | `model/Book.ets` | 全字段对齐（另含 1.0 兼容字段，见 §3.1） |
| `data/entities/BookChapter.kt` | `model/BookChapter.ets` | 字段子集 |
| `data/AppDatabase.kt`（25 实体） | `data/DbHelper.ets`（2 表） | 部分 |
| `data/dao/BookDao.kt` | `data/BookRepositoryImpl.ets` | 部分 |
| `data/dao/BookChapterDao.kt` | `data/ChapterRepositoryImpl.ets` | 部分 |
| `help/config/ReadBookConfig.kt` | `model/ReadConfig.ets` | 全字段对齐（旧名以别名保留，见 §3.1） |
| `model/localBook/TextFile.kt` | `service/TxtBookParser.ets` | 重写 |
| `model/localBook/EpubFile.kt` | `service/EpubBookParser.ets` | 重写 |
| `ui/main/bookshelf/` | `view/BookshelfView.ets` | 极简 |
| `ui/book/read/` | `view/ReaderView.ets` | 极简 |
| `app/src/main/assets/defaultData/*.json` | （待接入 `resources/rawfile/`） | 未接入 |

### 3.1 全字段对齐与兼容字段

`model/Book.ets`（上游 35 个主构造字段）与 `model/ReadConfig.ets`（上游 109 个构造参数）已逐项对齐
名字、类型、默认值与列语义，不再是"字段子集"。为不中断 1.0 调用点，两者各保留一层兼容名：

- **`Book`**：`originType`（1.0 本地格式枚举 `BookOrigin`）与 `coverPath`（1.0 封面路径）是
  **真实字段**，由 `BookRepositoryImpl` 在读写时与 `origin` / `type` / `coverUrl` 互相推导、同步；
  `groupId` / `orderNum` 是访问器，映射到上游 `group` / `order`。
- **`ReadConfig`**：旧名全部是访问器——`fontSize` → `textSize`、`lineHeight` → `lineSpacingExtra`
  （倍数 = `lineSpacingExtra / 10`）、`pagePadding` → `paddingLeft`（写入时四边同写）、
  `showChapterTitle` → `titleMode`（`2` = 隐藏）。

ArkUI `@Prop` 深拷贝只保留数据属性、丢弃类原型，**访问器在 `@Prop` 组件里读不到**。因此 view 层
（`view/ReaderView.ets`、`view/SettingsSheet.ets`）只能读真实字段：上述旧名在 view 内一律改用上游名，
`originType` / `coverPath` 则因为被保留成真实字段才能继续读。新写的 view 代码不要读 `Book` /
`ReadConfig` 的访问器别名。

## 4. 每次同步的步骤

1. `scripts/sync-upstream.sh` 看上游新增了什么提交、改了哪些文件（上游的 `harmony/` 子树已抽成本仓，脚本默认排除）
2. `--merge` 合并
3. 按 §3 映射表逐项判断：哪些上游改动落在"已移植"的模块上
4. `scripts/build.sh` 验证鸿蒙端仍可构建
5. 需要补的功能，参考实现见 §5

## 5. 参考实现（GPL-3.0，只借鉴，不整包引入）

- `hbxs0571/legado-with-md3-harmonyos`：同一 MD3 分支的鸿蒙重写，129 个 `.ets` / 65k 行 / 38 页，按上游界面逐块对照（1168 行对照表）。移植某个模块前先看它怎么做的。
- `wip3l/harmony-book-source-engine`：书源解析内核（CSS/XPath/JSONPath/正则/`@js:`，QuickJS 沙箱 + ArkWeb 请求层）。
  **只作参照实现与差分对照，不作为依赖引入**——理由见 `.refs/source-engine/ASSESSMENT.md` §3.2：它没有 `BookSourceEngine` 门面（搜索/发现/详情/目录/正文的调度由宿主实现）、CSS 是子集、仅 arm64+x86_64、bus factor 1。
  我们的方案是自己翻译 `model/analyzeRule`（已完成 L1a）+ 自编 QuickJS NAPI（见 `.refs/jsengine-case/ASSESSMENT.md`）。

两者都是 GPL-3.0，与本仓库许可兼容；引用代码必须保留原作者版权声明与来源说明。
