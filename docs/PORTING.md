# 与上游同步

本仓库是 Android 优先的渐进迁移仓库；鸿蒙端是**纯附加子树** `harmony/`，不改任何 Android 文件。

## 1. 为什么这样放

- `git merge origin/main` 永远不冲突：上游只动 `app/`、`modules/`、`docs/`，鸿蒙端只动 `harmony/`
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
| `data/entities/Book.kt` | `model/Book.ets` | 字段子集 |
| `data/entities/BookChapter.kt` | `model/BookChapter.ets` | 字段子集 |
| `data/AppDatabase.kt`（25 实体） | `data/DbHelper.ets`（2 表） | 部分 |
| `data/dao/BookDao.kt` | `data/BookRepositoryImpl.ets` | 部分 |
| `data/dao/BookChapterDao.kt` | `data/ChapterRepositoryImpl.ets` | 部分 |
| `help/config/ReadBookConfig.kt` | `model/ReadConfig.ets` | 部分 |
| `model/localBook/TextFile.kt` | `service/TxtBookParser.ets` | 重写 |
| `model/localBook/EpubFile.kt` | `service/EpubBookParser.ets` | 重写 |
| `ui/main/bookshelf/` | `view/BookshelfView.ets` | 极简 |
| `ui/book/read/` | `view/ReaderView.ets` | 极简 |
| `app/src/main/assets/defaultData/*.json` | （待接入 `resources/rawfile/`） | 未接入 |

## 4. 每次同步的步骤

1. `harmony/scripts/sync-upstream.sh` 看上游新增了什么，以及是否碰过 `harmony/`
2. `--merge` 合并
3. 按 §3 映射表逐项判断：哪些上游改动落在"已移植"的模块上
4. `harmony/scripts/build.sh` 验证鸿蒙端仍可构建
5. 需要补的功能，参考实现见 §5

## 5. 参考实现（GPL-3.0，只借鉴，不整包引入）

- `hbxs0571/legado-with-md3-harmonyos`：同一 MD3 分支的鸿蒙重写，129 个 `.ets` / 65k 行 / 38 页，按上游界面逐块对照（1168 行对照表）。移植某个模块前先看它怎么做的。
- `wip3l/harmony-book-source-engine`：书源解析内核（CSS/XPath/JSONPath/正则/`@js:`，QuickJS 沙箱 + ArkWeb 请求层），做在线书源时直接用。

两者都是 GPL-3.0，与本仓库许可兼容；引用代码必须保留原作者版权声明与来源说明。
