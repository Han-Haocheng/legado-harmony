# remote-book-wiring —— 远程书导入平台装配与落库桥（issue #796；无 golden）

来源：任务卡 #796（父卡 #785，blocked_by #795）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（UPSTREAM.lock）；
基线 `origin/main @ d680933`（#795 合并后合入）。上游源码前缀 `app/src/main/java/io/legado/app/`，产品落点前缀 `entry/src/main/ets/`。

## 被测物（产品真身，非转写）

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/service/remote/RemoteBookPlatform.ets` | 平台端口实现：`RemoteBookWebDavPlatformImpl implements RemoteBookWebDavPlatform`（7 方法）+ `RemoteBookShelfPortImpl implements RemoteBookShelfPort`（1 方法）；存储口径为 C 类平台替身（沙箱 `books` 落盘） |
| `entry/src/main/ets/service/remote/RemoteBookImportBridge.ets` | 落库桥：`new ImportPlatform(context, AppDatabase.getStore())` → `await platform.prepare([uri])` → `createLocalBook().importFiles(uri)` → `BookRepository.getBook` 按 `bookUrl` 回读持久行 |
| `entry/src/main/ets/di/AppModule.ets` | 组合根：`bookRepo` 就绪后安装两个端口（早于任何 `AppWebDav.upConfig()`）、`RemoteBookRepositoryDeps.importFiles` 端口指向真桥、`init` 末尾 fire-and-forget 触发 `AppWebDav.upConfig()` + `BackupSettingsRepository.subscribe` |
| `entry/src/main/ets/model/remote/{RemoteBookWebDav,RemoteBook}.ets` | 端口接口（7 / 1 方法清单由本 case 从模型派生）与模型 sha 未越界对照 |
| `entry/src/main/ets/data/repository/RemoteBookRepository.ets` | `RemoteBookRepositoryDeps.importFiles` 异步端口形态与调用点（#795 落位） |
| `entry/src/main/ets/ui/book/import/RemoteBookScreen.ets` | 旧「未移植」文案清理（功能点 6–10 仍为 `[ ]`，本屏视图未接线） |
| `docs/known-deviations.md` / `docs/facts/reuse-index.json` | 替身可证/失效范围、`Book.save()` 标签组规则缺失、启动 `upConfig` 触发差异；两个新族登记 |

## 证据边界（不许夸大）

- **无 golden**：本卡是平台装配/接线卡——`RemoteBookWebDavPlatform` / `RemoteBookShelfPort` / `RemoteBookImportBridge` 是平台边界实现，没有可与上游 Kotlin 逐项对拍的产物。按 AGENTS.md §4.1，本 case 不产等价性证据，只给源级判据（s1 15 项）+ 平台替身/落库桥控制流重放（s2 13 项）。
- **s1 只证明源码级读数**：接口 7+1 方法从模型接口派生后全覆盖；`AppModule.init` 两端口各装 1 次且早于 `AppWebDav.of` / 首次 `upConfig` / `initialized`；`importFiles` 端口指向真桥且旧 fail-closed 文案全产品树 0；桥调用序；替身默认值/落盘/`content://` 拦截；启动 `upConfig` 触发；旧文案清理；模型 sha 与既有 `model-remote-m5` / `model-m3-localbook` 钉一致；`reuse-index` 两族登记；新文件无反向依赖且被 `AppModule` import。
- **s2 是行为重放，不是 ArkTS 运行时等价**（PIPELINE 硬性规则 8）：把两个新文件逐字复制成 `.ts`（只把 import 指到 `out/remote-book-wiring/src/stubs.ts`）在 Node 驱动。替身面 = `SettingsGateways` / `FileUtils` / `NetworkUtils.isAvailable` / `StringExtensions.isContentScheme` / `ImportFiles{safeFileName,pathOf,uriOf}` / `RdbBookStore` / `ImportPlatform` / `AppDatabase` / `BookRepository`；只证替身控制流（默认位置回落、写 `<filesDir>/books/<safeFileName>`、写失败抛错、`content://` 拦截、书架同步查询、桥 `prepare → importFiles → getBook` 序与回读），不证真实 WebDAV 网络、SAF 权限、RDB 落库、文件 IO。
- **平台替身失效范围**（完整登记见 `docs/known-deviations.md`「远程书导入平台端口（issue #796，2027-01-03，C 类平台替身 + B 档装配差异）」）：不申请/不读取 SAF 权限与 content:// 目录树；`defaultBookTreeUri` 被配置为非空自定义值时 `saveBookFile` 仍写沙箱 `books`；上游 `NoBooksDirException`/`SecurityException` 与模型「没有设置书籍保存位置!」在替身下不可达；`content://` 的 `readContentBytes`/`uriPath` 不支持。`RemoteBookImportBridge` 为异步桥且回读持久行；`Book.save()` 缺 `applyTagGroupRulesForBook`；启动 `upConfig` 订阅无 4 字段 `distinctUntilChanged`。
- **不在本卡范围**：`book.importRemote` bridge 注册（#791）；旧 ArkTS `RemoteBookScreen` 功能点 6–10 视图接线与目录选择 UI（另卡）；`flutter_module/**`；1:1 面逻辑本体（#795）。

## 复现

```bash
node cases/remote-book-wiring/prepare.mjs                       # 产品依赖 pin 校验（漂移即 exit 2）
node cases/remote-book-wiring/verify.mjs --stage all --json     # s1 15 + s2 13
node scripts/gate-harmony-slice.mjs --case remote-book-wiring --no-cache --json
```

判据：退出码 0 且 `pass=true`、`items=28`（s1 15 项 + s2 13 项）。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/remote-book-wiring/verify.mjs` | `4bd765b3921b58ca43b8c4427cd3b9d2140a36d324860821aea2a3aa94456ac9` |
| `cases/remote-book-wiring/case.json` | `d132f3af2799ad0c148379f495cbd4b44433ea0bfc8240159dd11e5ce17a68b4` |
| `cases/remote-book-wiring/prepare.mjs` | `92f0a957062809b237d6478a556e09c6ee8bbc73367f5286a81f40af4da1d9c5` |
| `entry/src/main/ets/service/remote/RemoteBookPlatform.ets` | `3e0eddd5949aa7ec2ada5b7f115dad66b1fd752eab0681e34001071efa62afb8` |
| `entry/src/main/ets/service/remote/RemoteBookImportBridge.ets` | `808e65f895d04f3f03d43541986d63403de5796bd94c2e93294507078e9b85ed` |
| `entry/src/main/ets/di/AppModule.ets`（组合根装配：两端口安装/importFiles 真桥/启动 upConfig） | `e2026e416688d950110dd19d46c964ce1ecfcd0a71182813544b3cd0bf4a7283` |
| `entry/src/main/ets/model/remote/RemoteBookWebDav.ets` | `2406eb7678bc907144fffdf88897c01c62f0febb23dcd24553fc94943cc53c00` |
| `entry/src/main/ets/model/remote/RemoteBook.ets` | `d39449e724b0aebcd4a5cbbf9479107f62f878f265db19f36fd45f414286338f` |
| `entry/src/main/ets/model/localBook/LocalBook.ets` | `8ec28472de52baf5c51fffedeefed1e8c583fe50bb1b2897996ffd6e05ca5a24` |
| `entry/src/main/ets/data/repository/RemoteBookRepository.ets` | `e1e71a1c14350f3d7674b0a2eb7a8b978eceeb85b9cd7149930c338bae02105c` |
| `entry/src/main/ets/ui/book/import/RemoteBookScreen.ets` | `b197fb3a2742ef4ca8f89aab76ca9b6b7d5a877f8480c2be8df145637d1956bc` |

本 case 无 golden；上表只锁被测物与 harness 本体的哈希（改动即变化），复核时重跑「复现」三行并对表内文件重算 sha256。

## 未覆盖（登记，不阻塞）

- 真实 WebDAV 网络（PROPFIND/MKCOL/PUT/GET）与 `downloadRemoteBook` 端到端落盘→导入未验证。
- 真实 RDB 落库、`BookRepository.getBook` 回读持久行的设备行为未验证（s2 用替身断言调用序与回填）。
- SAF 权限/目录树、`content://` 读写不支持（替身失效范围）；目录选择 UI 另卡（blocked_by #796）。
- `Book.save()` 的 `applyTagGroupRulesForBook` 副作用未接（导入瞬间不自动套标签组规则）。
- 启动 `upConfig` 只在 `AppModule.init` 装配一次 + 订阅重触发，未做 4 字段 `distinctUntilChanged`。
- ArkTS 编译期/运行期等价由 Lead 的 reach + 全量构建与设备点检补证。
