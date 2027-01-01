# domain-b1 —— domain 批 1：薄壳委托 usecases×7 + OtherConfigAuxiliaryGateways

来源：任务卡 #606（侦察表 `.tmp-work/domain-inventory.md`，#603）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`；
产品落点树 `origin/main` `0437781`。上游路径前缀 `app/src/main/java/io/legado/app/`，产品路径前缀 `entry/src/main/ets/`。

## 证据边界

- golden 由闭包内上游 Kotlin 真身（8 目标 + 4 直接依赖）经 kotlinc 编译执行产出；4 条边界替身
  （`BookSourceCheckGateway` / `BookDomainRepository` / `SearchRepository` / `SearchBook`）只经
  `manual-extractions.json` 的内联 content 注入，闭包目录自身保持干净。
- 重放跑的是产品 `.ets` 复制出的 `.ts`（Node `--experimental-strip-types`；`prepare.mjs` 只改 import 后缀与接口类型导入），
  证明的是 ETS 语义与本案替身语义一致；**不是** ArkTS 运行时等价，也**不等于**与原 Android 实现等价。
- 7 个 usecase 都是薄壳委托，A 类只覆盖：委托到哪个 Gateway/Repository 方法、参数顺序与取值、是否真 await、
  异常是否透出、`UpdateBooksGroupUseCase` 的 mapNotNull 语义。真实实现（Room/文件/网络/AppModule 装配）在证据范围外。
- `OtherConfigAuxiliaryGateways` 是纯声明文件：行为面只证 `DirectLinkRule` 默认值与字段，加三个接口的方法名集合
  （上游侧 Java 反射、产品侧源码解析）；参数类型与 Promise 形态靠源码对照，本 case 不证明运行时。

## 上游 → 产品对照（8 文件 / 119 行）

| 上游文件（`domain/` 下） | 行 | 产品 `.ets`（`domain/` 下） | 形态映射 |
|---|---|---|---|
| `usecase/AppStartupMaintenanceUseCase.kt` | 12 | `usecase/AppStartupMaintenanceUseCase.ets` | suspend→async |
| `usecase/BackupRestoreUseCase.kt` | 15 | `usecase/BackupRestoreUseCase.ets` | suspend→async；`String?`→`string \| null` |
| `usecase/BookSourceCheckUseCases.kt` | 8 | `usecase/BookSourceCheckUseCases.ets` | `operator fun invoke`→方法 `invoke`；suspend→async |
| `usecase/RemoveBookGroupAssignmentUseCase.kt` | 12 | `usecase/RemoveBookGroupAssignmentUseCase.ets` | suspend→async；`Long`→`number` |
| `usecase/SaveSearchBooksUseCase.kt` | 11 | `usecase/SaveSearchBooksUseCase.ets` | 两个 `save` 重载→`save(book)` + `saveMany(books)` |
| `usecase/ShrinkDatabaseUseCase.kt` | 11 | `usecase/ShrinkDatabaseUseCase.ets` | 上游同步→本端 Promise（gateway 口径） |
| `usecase/UpdateBooksGroupUseCase.kt` | 25 | `usecase/UpdateBooksGroupUseCase.ets` | `(Long)->Long`→`(group: number)=>number`；仓库边界 `Set`→`string[]` |
| `gateway/OtherConfigAuxiliaryGateways.kt` | 25 | `gateway/OtherConfigAuxiliaryGateways.ets` | data class→只读字段类；同步 `isProcessTextEnabled`→Promise |

直接依赖（未在本批重写，直接复用产品已落地的 canonical）：`domain/gateway/AppStartupGateway.ets`、
`domain/gateway/BackupRestoreGateway.ets`、`domain/gateway/DatabaseMaintenanceGateway.ets`、
`domain/gateway/BookSourceCheckGateway.ets`、`domain/repository/BookDomainRepository.ets`、
`data/repository/SearchRepository.ets`、`data/entities/SearchBook.ets`、`domain/model/BookGroupAssignment.ets`。

## 场景表（8 场景 / 49 项）

| # | 场景 | 项 | 断言 |
|---|---|---|---|
| 01 | `s01_app_startup_maintenance` | 5 | 转发 `deleteNotShelfBooks()`；挂起门未放开前不完成；异常 `startup-boom` 透出 |
| 02 | `s02_backup_restore` | 7 | `backup(null,"webdav")` 与 `backup("download/x.zip","local")` 参数原样；`restoreLocal(uri)`；await；两类异常透出 |
| 03 | `s03_book_source_check` | 6 | `check(sourceIds,keyword)` 的 Set 与空关键字；await；异常 `check-boom` 透出 |
| 04 | `s04_remove_book_group_assignment` | 6 | `removeGroupFromBooks(5)` 与 `(0)`；await；异常 `remove-boom` 透出 |
| 05 | `s05_save_search_books` | 7 | `save(book)` 包成单元素列表；`saveMany(list)` 同引用透传；空列表也透传；await；异常 |
| 06 | `s06_shrink_database` | 3 | `shrink()` 单次调用；异常 `shrink-boom` 透出（上游同步，不比 await） |
| 07 | `s07_update_books_group` | 10 | replaceGroup 只写变化行；transform 输入序 `1,2`；空 bookUrls 不查库且不调 transform；无变化仍调 `updateBookGroups([])`；await；两类异常 |
| 08 | `s08_other_config_auxiliary` | 5 | `DirectLinkRule` 默认 `compress=false` 与显式 `true`；三接口方法名（排序） |

每行格式（场景页文本）：`call=...`、`count=N`、`awaitBeforeOpen=...`、`awaitAfterOpen=...`、`error=...`；
委托日志格式 `方法名(参数名=值,...)`，多调用以 ` ; ` 连接，列表逗号连接，赋值 `bookUrl:group` 逗号连接。

## 期望值推导（关键条目）

| 条目 | 期望 | 上游依据 |
|---|---|---|
| s01 `call` | `AppStartupGateway.deleteNotShelfBooks()` | `AppStartupMaintenanceUseCase.kt:9-10` 直接委托同名方法 |
| s02 `calls` | 两次 backup + 一次 restoreLocal，参数顺序 `(path, mode)` 与 `(uri)` | `BackupRestoreUseCase.kt:8-13` 逐字转发，仓储/网关不重排参数 |
| s03 `call` | `ids=s1,s2,s3`（排序后记录，Set 原样传入） | `BookSourceCheckUseCases.kt:6-7` 单表达式委托 `gateway.check(sourceIds, keyword)` |
| s04 `errorCall` | 传 `0` 也要真的调到仓储 | `RemoveBookGroupAssignmentUseCase.kt:9-10` 无 0 特判 |
| s05 `listSameReference` | `true` | `SaveSearchBooksUseCase.kt:9-10` 的 `save(list)` 直接传 list；`save(book)` 才包 `listOf(book)` |
| s06 `call` | `DatabaseMaintenanceGateway.shrink()` | `ShrinkDatabaseUseCase.kt:8-9` 同步委托；本端 gateway 统一 Promise，故不设 await 行 |
| s07 `replace.calls` | 只写 `u1:7,u3:7`（u2 原组 7 不变被丢掉） | `UpdateBooksGroupUseCase.kt:15-23` 的 mapNotNull：`targetGroup == book.group` 返回 null |
| s07 `empty.calls` | `none`（连 getBookGroupAssignments 都不调） | `UpdateBooksGroupUseCase.kt:14` `if (bookUrls.isEmpty()) return` |
| s07 `nochange.calls` | 仍调用 `updateBookGroups(assignments=)`（空列表） | `UpdateBooksGroupUseCase.kt:23` 无条件调用 updateBookGroups |
| s08 `DirectLinkRule.default` | `compress:false` | `OtherConfigAuxiliaryGateways.kt:7` 默认参数 `compress: Boolean = false` |
| s08 `*.methods` | 反射 `declaredMethods` 名（过滤 `$`，排序） | `OtherConfigAuxiliaryGateways.kt:10-25` 三个接口的成员声明 |

## 复现

```bash
# 三 stage（prepare → replay → fidelity）
apk2hap case --case cases/domain-b1 --refs .tmp-work/refs --json --timeout 180000

# 仅当需要重算 golden 时（先跑 prepare，把 pin commit 的 12 文件闭包与 harness 落到 refs 下）
node cases/domain-b1/src/prepare.mjs --refs .tmp-work/refs
"$APK2HAP_BIN" gen-golden --lang jvm --src .tmp-work/refs/domain-b1/closure \
  --main .tmp-work/refs/domain-b1/closure/Main.kt \
  --manual-extractions cases/domain-b1/manual-extractions.json \
  --out out/case/domain-b1/golden --json
```

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems=49`；`apk2hap case` 三 stage PASS。
重算 golden 后把 `out/case/domain-b1/golden/golden.json` 拷回 `cases/domain-b1/golden.json`（提交物是 case 目录这一份）。

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `cases/domain-b1/golden.json` | `36dccaee3ff1917d1bb2c5036f98d23e6aa3fccbddb23ebb7376be750ef7af37` |
| `cases/domain-b1/harness/Main.kt` | `5aa8f8f44b52d44705ea10372f2efb58f40978f5d6724b39c9d0a6c4b2dd9ebf` |
| `cases/domain-b1/manual-extractions.json` | `1122b22306fa36bb934d1bc70d357b578ac547e1a66469bb2c17f51dbd1b6159` |
| `cases/domain-b1/src/prepare.mjs` | `233caa379e3056a65287747e51d5256e89c083c855f23ca544dea1882f5e110b` |
| `cases/domain-b1/src/scenarios.ts` | `50bb19f32915c1e01fcbb35a73f5b0416f8963629bf53995fd366d10a58edf8a` |
| `cases/domain-b1/case.json` | `da651ab0f63db5633838e6da86311710790b06942b7df60930ca159508c6dcfe` |

## 转写面（重要）

- 8 个目标文件的转写面闭合：上游 8 个 `.kt` 全部落到产品同名路径 `.ets`，没有未转文件。
- 4 个直接依赖的 `.kt`（3 个 gateway 接口 + `BookGroupAssignment`）只用于 golden 闭包编译，产品侧复用已落地的同名文件，
  不在本 case 重建；`BookSourceCheckGateway` 产品侧已有完整实现，golden 侧替身仅保留 `check` 方法。
- `UpdateBooksGroupUseCase` 在仓库边界把 `Set<String>` 转成 `string[]`，原因是产品 `BookDomainRepository` 采用数组签名；
  golden 的 Fake 在 Kotlin 侧记录排序后的 Set，两侧文本一致，但「Set→数组」这层改写是产品口径，未在 golden 中直接验证。
