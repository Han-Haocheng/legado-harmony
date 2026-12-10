# help-bubble-package-manager（上游 `help/config/BubblePackageManager.kt` 513 行 → `entry/src/main/ets/help/config/BubblePackageManager.ets`）

段评气泡包管理：目录契约 `bubblePackages/<dirName>/bubble.json` + 可选 `assets/`、`images/`；
内置包、导入（zip）、导出（zip）、删除、整树替换（备份恢复）、当前包缓存。

> **本件不产 golden。** 上游依赖 `kotlinx.coroutines`（`withContext(IO)`/`Mutex`/`suspend`）、`android.net.Uri`、
> `splitties.appCtx`，JVM 对拍不可得（Lead 2026-12-05 裁决：单独立批「降级人写移植」，归 1:1 面但证据形态降级）。
> 判据改为「**逻辑一致 + 可断言**」：状态转移、文件树结果、失败回滚痕迹；且**不得用桩自证**。

## 判据与读数

| 项 | 判据 | 读数 |
|---|---|---|
| 可断言场景 | 8 个场景全部给出期望读数 | `scenarios` 阶段 PASS（原始输出见下「场景读数」） |
| 收口：import 链 | 屏幕 → 管理器 → 五件依赖，9 跳全在 | `import-chain` 阶段 PASS：`{"chainHops":9,"placeholderGone":true,"reachable":true}` |
| 占位消失 | 屏幕文件不含「未移植」 | 同上 `placeholderGone:true` |
| case | 两阶段均 fail-closed | `pass=true counts={pass:2,warn:0,fail:0,skip:0}` |

## 场景读数（`node cases/help-bubble-package-manager/assert.mjs`）

```
s1-install=demo|files=assets/a.png,bubble.json|source=LOCAL
s1b-no-staging=0
s2-active=demo|current=demo
s3-entries=builtin_default,demo|count=2
s4-created=手动包|files=bubble.json|count=3
s5-failed=package resource is missing: assets/none.png|leftovers=0|temp=0
s6-export=true|manifest=true
s7-deleted=true|active=demo
s8-replaced=1|tree=pkg-a/bubble.json
```

- s1 导入 zip：目录树 = `assets/a.png,bubble.json`，来源 LOCAL，暂存目录零残留
- s2 状态转移：`apply` 后 `activeDirName` 与 `currentEntry().dirName` 同步为 `demo`
- s3 列表：`builtin_default` 在前 + 本地包，count=2
- s4 手动新建（`dirName` 留空 → 按 name 推导）：落 `bubble.json`，count=3
- s5 **失败回滚**：清单引用不存在的 `assets/none.png` → 抛 `bubble package resource is missing`，root 下 `.staging-*` 残留 0、`temp/` 残留 0
- s6 导出：产物非空且能被自己的 `containsManifest` 认作气泡包
- s7 删除：目录消失，活跃包不受影响（`demo` 仍在）
- s8 整树替换：安装 1 个包，root 变成 `pkg-a/bubble.json`

## 转写面（重要）

| 上游成员 | 本端状态 | 说明 |
|---|---|---|
| `BUILTIN_DIR_NAME`/`DEFAULT_*`/`MIN_SIZE_SCALE`/`MAX_SIZE_SCALE`/`packageFileName`/`defaultBubblePath` | 已转 | 常量逐字，值不变 |
| `Config` / `Entry` / `Source` | 已转 | 字段名与顺序保留；`Source` 因 ArkTS 不能在类内声明枚举，提升为模块级 `BubblePackageSource`（值 `BUILTIN=0/LOCAL=1` 不变） |
| `builtinConfig/builtinEntry/activeDirName/apply/currentEntry/invalidateCurrentEntry` | 已转 | 缓存键比较、失败回退内置包逐字 |
| `loadEntries` / `localPackageDirs` | 已转 | 排序：`updatedAt` 降序 → name → dirName |
| `addOrUpdate` | 已转 | 含「可编辑旧条目复用目录名」、`uniqueDirName`、`createdDirectory` 失败清理 |
| `deleteLocal` | 已转 | 内置包直接 return；删的是活跃包时回退内置 |
| `installStagedPackage` / `replacePackageTree` | 已转 | `importMutex` → Promise 串行锁；清单校验 + 目录名同源校验 + 逃逸校验 |
| `exportZip` | 已转（**压缩方式降级**） | 见 C 类「DEFLATE → STORE」 |
| `importZip` / `importZipBytes` | 已转 | 解压 → 清单校验 → 暂存 → 事务安装 → 清理 |
| `importZipUri` | **部分转写** | 上游收 `android.net.Uri` 并经 `contentResolver.openInputStream`；本端只接受**应用沙箱内文件路径**，`content://` 无对应物（见 C 类失效范围） |
| `readImportedConfig/validateImportedConfig/normalizeConfig/normalizeStoredConfig/normalizeColorOrBlank/safeImportedDirName/uniqueDirName/localDir/isPackageDirName` | 已转 | 校验顺序、消息文本逐字 |
| `isBubblePackageZip` | 已转 | 收 `Uint8Array`（`InputStream` 无对应物） |
| `loadLocal/readEntry/deletePathBestEffort` | 已转 | 隐藏目录/临时目录过滤、`recoverInterruptedCommit` 前置 |
| 预览位图缓存 `BubblePreviewCache` | **不在本件** | 上游就在 `ui/config/bubble/BubblePreviewCache.kt`，属视图面 |

## C 类（平台替身，逐条「可证 / 失效」）

1. **coroutines → async**
   - 可证：`withContext(IO)` 的串行语义（`importMutex.withLock`）由 Promise 链实现，s1/s5/s8 的顺序与互斥可观测；
     `suspend` → `async` 使所有调用点保持 `await` 形态。
   - 失效：IO 线程调度、取消传播（`CoroutineScope` 取消 → 放弃写盘）未实现；并发导入的**真实**竞态未被压测（只用单线程串行场景）。
2. **Uri → string**
   - 可证：沙箱内路径的导入（s1）。
   - 失效：`content://`（系统文件选择器、需要 `openInputStream` 权限的 URI）无法导入——本端没有 `contentResolver`；`file://` 也按纯路径处理。
3. **splitties.appCtx → 显式 ctx**
   - 可证：`configure(AppModule.context.filesDir)` 后 root/importCache/temp 三处路径与上游 `externalFiles` 同构（s1 文件树）。
   - 失效：上游 `externalFilesDir` 在「应用卸载但外部存储保留」时可残留，本端随应用数据一起清除（与 `BookCacheMaintenanceRepository` 同一 C 类口径）。
4. **GSON → JSON.stringify/parse**
   - 可证：`Config` 11 个字段的写出/读入与默认值（`fromJson` 缺字段回退），s1/s4 清单往返一致。
   - 失效：GSON 的类型宽松（数字字符串、未知字段策略）未逐条对齐；未知字段本端丢弃。
5. **DEFLATE → STORE（`exportZip`）**
   - 可证：产物是合法 zip，能被本端 `containsManifest` 与标准解压器读出，条目内容与原目录一致（s6）。
   - 失效：压缩率与上游不同（体积更大）；文件名非 ASCII 时用 UTF-8 标志位写出，未测 Windows 解压器兼容性。
6. **File/IOException → string/Error**
   - 可证：6 条消息文本（`bubble directory escapes package root`、`bubble package target already exists`、`failed to stage imported bubble package`、`staged/installed bubble package identity mismatch`、`invalid bubble directory`、`bubble package manifest is missing/empty or too large`）。
   - 失效：`catch (IOException)` 的类型层次、`canonicalFile` 的符号链接解析（本端用 `..` 规范化）。
6b. **异常链（`cause`）→ `reason` 文本**
   - 上游 `AtomicFileRestoreException(msg, cause)` / `BubbleDirectoryRestoreException(msg, cause)` → 本端只保留 `reason: string`（`cause.message`），
     因为 ArkTS 的 `Error` 没有 `cause` 成员（构建实测 2 处报错）。
   - 可证：异常实例的类型与消息文本（case 已断言消息）；失效：`error.cause` 的异常链遍历（上游若有用例取 cause 会取不到）。
6c. **`ReadSettings.copy()` → `clone()`**
   - 上游 `it.copy(paragraphBubblePackage = …)` 是 data class 的 copy；本端 `ReadSettings` 已有等价入口 `clone()`
     （`help/config/settings/ReadSettings.ets:523`，逐字段浅拷贝，与上游 copy 一致）。
   - 按 Lead 要求**不为这一处给 ReadSettings 加 copy**、不动模型面；可证：字段拷贝结果；失效：无（同一实现）。

7. **`File.canonicalFile` → 规范化路径**：可证父目录包含检查（逃逸被测于 s5 的反向路径）；失效：符号链接指向 root 外的场景。
8. **同步 → async 的 setter**：`BubbleSettings.setActiveDirName` 在上游是 `suspend`，本端网关写入是同步的，`async` 外壳只保持调用点形态；失效：跨次写入的顺序保证（本端串行锁已覆盖 import 路径）。

## 双向引用（同批解开，未造常量宿主）

- `BubbleSettings.kt:14` 引用 `BubblePackageManager.BUILTIN_DIR_NAME`；`BubblePackageManager.kt:141` 引用 `BubbleSettings.activeDirName`。
- 本端两个文件互相 import，只在**调用时**取值（双方都无顶层求值依赖），ArkTS 循环 import 在此形态下可用；未引入任何中间常量宿主。

## 收口判据（Lead 要求，脚本化）

`node cases/help-bubble-package-manager/check-chain.mjs` → `{"chainHops":9,"placeholderGone":true,"reachable":true}`，逐跳：

```
ui/config/bubbleConfig/BubbleConfigScreen.ets:6        → help/config/BubblePackageManager
help/config/BubblePackageManager.ets:8/9/12/13/10/11   → AtomicTextFileStore / BubbleDirectoryTransaction /
                                                          PackageResource / BubbleSvgPolicy / BubblePackageArchive / BubbleSettings
help/config/BubbleSvgPolicy.ets:1                      → PackageResource
help/config/BubbleDirectoryTransaction.ets:3           → AtomicTextFileStore
```

四件（`AtomicTextFileStore`、`BubbleDirectoryTransaction`、`PackageResource`、`BubbleSvgPolicy`）此前都无既有 import，
**本批第一次进入编译可达面**；`BubblePackageManager`、`BubbleSettings` 同批进入。

## 证据边界

- 无 golden（见开头裁决），不宣称等价性；只宣称上表的可断言读数。
- 未覆盖：真机 `filesDir` 权限/磁盘满、`content://` 导入、并发导入竞态、ZIP 导出的跨平台解压兼容性。
- 构建与安装由 Lead 跑，本件不做 hvigor、不做 git 写。

## 替换即删除

- 本端此前没有气泡包管理器实现（屏幕里有「未移植」占位与一处 TODO toast），本批删除该占位并接上真实调用；
  `BubbleConfigScreen` 的列表行/编辑向导/导入弹窗仍属视图面，未在本件声称完成。

## 复现

```
node cases/help-bubble-package-manager/check-chain.mjs      # 收口：import 链 9 跳 + 占位消失
node cases/help-bubble-package-manager/assert.mjs           # 8 个可断言场景（无 golden）
apk2hap case --case cases/help-bubble-package-manager --refs refs --json   # 两阶段 fail-closed
```

`assert.mjs` 会把产品 `.ets` 复制到 `out/help-bubble-package-manager/` 再改 import（kit → 垫片、DI → shim、
`BubbleSettings` → 可断言的 stub），**只证 ETS 语义**，不是 ArkTS 运行时等价。

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/BubblePackageManager.ets` | `f66cfbabed71d28bc699a93cdfe4cb5c2ebfaeb2ae7940d4a63cf1042557b2e7` |
| `entry/src/main/ets/help/config/BubbleSettings.ets` | `5363cb3a26b63cff42aa15884cc36e7be1f942aab0fb95d70d856a2c9dc25456` |
| `cases/help-bubble-package-manager/scenarios.ts` | `36a7789df08ce94696413756ec6de9f0dbbb4811e219d7b90aafffd5b32f0f84` |
