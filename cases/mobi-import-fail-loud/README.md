# mobi-import-fail-loud —— MOBI/AZW3 导入拒识（#345，fail-loud 闸口）

被测物：`entry/src/main/ets/service/ImportService.ets` 的 #345 导入闸口
（`:98-101` 闸 + `:136-149` collectUnsupportedMobiNames + `:100` 显式抛
`NoStackTraceException('暂不支持 MOBI/AZW3：…')`，先于 `:103` `platform.prepare`）
与 `entry/src/main/ets/help/book/BookExtensions.ets:67-71` 的 `isMobiFileName`
（`.mobi`/`.azw3`/`.azw`，忽略大小写）。`:288-289` 是补解析目录的第二道兜底（本 case 静态核序）。

## 判据（2026-12-15 实测，树 843ccfa）

| 项 | 读数 |
|---|---|
| replay | `ran=37`（rc=0），4 个拒识场景 + 混批 + txt 对照 + 拆闸阳性对照 |
| reject-checks | `pass=true ran=46 fail=0 extra=[]` |
| 拒识（mobi/azw3/azw/SAMPLE.MOBI） | `errorName=NoStackTraceException`、报错以 `暂不支持 MOBI/AZW3：` 开头且含选中文件名、写链调用=`construct`（零写入） |
| books 行数 | 每个拒识场景 `2→2`（内存 books 表替身，`writtenUrls` 本次=`0`） |
| 混批（txt+mobi） | 整批拒绝，报错含 `sample.mobi`，写链零调用 |
| txt 对照 | 不拒（`threw=false`）、`prepare` 被调 —— 拒识只针对 mobi/azw3/azw |
| 拆闸阳性对照 | `threw=false` 且 `importFilesBatch` 被调 —— 本 case 抓得到「闸口被拆」的回归 |
| fixture 自证 | 最小 MOBI 样例字节 60..68 = `BOOKMOBI`（PDB type=BOOK creator=MOBI） |

## 复现

```bash
node cases/_shared/runner.mjs --case mobi-import-fail-loud        # actual 侧（7 场景 + 内联最小 MOBI fixture）
node cases/mobi-import-fail-loud/reject-checks.mjs --json         # 46 项手写期望 + 静态闸口序
apk2hap case --case cases/mobi-import-fail-loud --refs refs --json  # 等价的 stage 编排入口（cwd=仓根）
```

判据：runner rc=0，且 reject-checks `pass=true / ran=46 / fail=0 / extra=[]`。

## 证据边界（重要）

- **覆盖面**：导入拒识闸口的决策与顺序——`importGivenFiles` 在任何平台写入之前，按
  `isMobiFileName`（产品真码）识别 `.mobi/.azw3/.azw` 并整批显式拒绝；以及「没有写链调用 ⇒
  books 表不可能有新行」这一顺序事实。（2026-12-16 #340 起「识别面后缀保留」这条静态读数改为判
  「picker 取单源 `importSuffixFilters()`」+「单源里仍带 `.mobi/.azw3/.azw`」，见 `reject-checks.mjs`
  的 `static.suffixFilterKept`；后缀表本身收敛到 `help/book/BookExtensions.ets`，本 case 的钉值随之刷新。）
- **不覆盖**：真实 RDB 落库（`RdbBookStore`，repoimpl 域 case 覆盖）/`LocalBook` 规划语义/
  EPUB-UMD-PDF 解析器行为/导入 UI。**本 case 不是等价性证据**：上游对 mobi/azw3 有真解析
  （`lib/mobi/**`），本端是 #345 登记的拒识缺口（fail-loud），两者不是一回事，不产 golden、
  不做保真对拍，不得据本 case 主张任何等价性。
- **重放替身**（只影响 Node 重放，不影响产品编译；都由 `replay-plan.json` 显式声明，替身文件头
  写可证/失效范围）：
  1. `@kit.*` / 实体 / DAO / 四个解析器 / `LocalBook` / `AppDatabase` / `Logger` →
     `stubs/` 下最小替身（拒识路径不触达它们的方法；`Logger` 只记内存）。
  2. `ImportPlatform` → **spy 替身**：只记录写入链三入口（`construct/prepare/createLocalBook/
     importFilesBatch`）是否被调。`books 行数 2→2` 的读数成立依据是「写链零调用」（真实产品里
     books 表唯一写路径就是这条链）；`rowsBefore/After` 是 spy 内存表读数，**不是**真实 RDB 读数。
  3. 探针替身：uri 视为沙箱绝对路径、name 取 basename（与真实 `FileProbes` 的文件 uri 同口径；
     content:// 媒体库 uri 形态不在重放面）。
- **阳性对照**（防 fail-open 自证）：`ImportServiceTampered.ts` 是同一产品源码的拆闸副本
  （`rejected.length > 0` → `false`，仅存在于 out/ 重放件，不入产品树）；checks 要求它表现为
  「无错 + 写链被调」，否则本 case 对「闸口被拆」零判别力，判红。
- **未验证项**：真机/模拟器上 picker 选中 .mobi 的端到端行为（设备角色另测）；`books` 真实
  RDB 表行数读数（`docs/facts/device-db-assertions.md` 口径）。

## fixture 说明

最小 MOBI 头样例在重放入口内联生成（`buildMinimalMobi()`：78 字节 PDB 头 + 1 条记录 +
`MOBI` 魔数，无真实正文），写入 `out/mobi-import-fail-loud/fixtures/`（case 隔离，gitignored）。
`.azw3/.azw` 是占位内容（拒识按文件名判，正文不参与——这正是闸口先于解析的事实）。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/mobi-import-fail-loud/case.json` | `fed63a96b67cd126f2b68934179c66322892fa36519b040822510c4dda011a46` |
| `cases/mobi-import-fail-loud/replay-plan.json` | `7501b1eaf0f95a42d775ec84446765376147b5c4a97d693874089bb0a13b9121` |
| `cases/mobi-import-fail-loud/replay-import.ts` | `d370bd11f68786fe819c5443f5d49f3fa5384c21917a443ab9db63c4d77ebb45` |
| `cases/mobi-import-fail-loud/reject-checks.mjs` | `4671c4d40bebeebb78d9c0cfa6399271d570dd4c0e378537b6fd5fa4ec27fe45` |
| `cases/mobi-import-fail-loud/import-golden.json` | `28a31985aff10cb620aea695173626ab0f3383943d8ebaaa5b929ad5de75ed84` |
| `cases/mobi-import-fail-loud/stubs/ImportPlatformSpy.ts` | `f38d7ad2c3acf82330c93ddb5769f170e08537032419144b8630bb457ddf13cc` |
| `cases/mobi-import-fail-loud/stubs/KitStubs.ts` | `bcc798b6d928d824300eaeb22311d167e61207eedb7fb2b4525a33474ddd4899` |
| `cases/mobi-import-fail-loud/stubs/EntitiesStub.ts` | `99fc8ece4abec90dc82cd2d30307e23cf367d020456a40d3b71dd12394b16f97` |
| `cases/mobi-import-fail-loud/stubs/ParsersStub.ts` | `91b967c12cdbea6a31a8233e8e0adff7d118eea723f68656beab115f8dcb2dcb` |
| `cases/mobi-import-fail-loud/stubs/SupportStub.ts` | `87be9a1d0f9e45542b9045b304e6f67d7955c2a2e0e409d6c2e17ce13714570c` |
| `entry/src/main/ets/service/ImportService.ets` | `380390a91b1b431e4fde10801261260d8d5f2c1284075f7ab906a05c8923426a` |
| `entry/src/main/ets/service/localBook/import/Models.ets` | `41b353e58b21e62414f93ae37f43f3decf40e4a28e9c3f3a68d7c99c48ec0d5a` |
| `entry/src/main/ets/service/localBook/import/Utils.ets` | `f6bd5870e8377c994ac794822ed02af651faddcc6ccff77424168ee7585bd3c6` |
| `entry/src/main/ets/help/book/BookExtensions.ets` | `642f9c8efbb11ac4b6425514d94a8419073c63bfa7035715dee0fefd27f31b28` |
