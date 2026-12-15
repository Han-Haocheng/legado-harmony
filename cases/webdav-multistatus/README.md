# webdav-multistatus —— WebDAV 执行面纯函数（1:1 面 · 逻辑层）

被测物（产品源码；`cases/_shared/runner.mjs` 按 `replay-plan.json` 原样复制成 .ts，不改一行逻辑）：

| 产品文件 | 覆盖面 |
|---|---|
| `entry/src/main/ets/help/http/OhosHttpMethod.ets` | 标准方法（走 `RequestOptions.method`）与扩展方法（走 `customMethod`）的判定与归一 |
| `entry/src/main/ets/help/webdav/WebDavXml.ets` | 207 Multi-Status 解析（`parseMultistatusEntries`）、`decodeForPath`、`parseRfc1123ToMillis`、`isDirResource` |
| `entry/src/main/ets/utils/AlphanumComparator.ets` | `AppWebDav.getBackupNames/lastBackUp` 用的自然序比较 |

上游：`lib/webdav/WebDav.kt`（parseBody / check / exists / makeAsDir）、`lib/webdav/WebDavFile.kt`、
`help/AppWebDav.kt`、`utils/AlphanumComparator.kt`，pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。

## 复现

```bash
node cases/_shared/runner.mjs --case webdav-multistatus
```

`cases/_shared/runner.mjs` 是 §5.1 的 canonical case runner：按 `replay-plan.json` 把三个产品 .ets
原样复制成 .ts，再 spawn `check.ts` 重放并逐项比对 golden；证据是这一行的一行 JSON 输出与退出码。
切片门禁 `gate-harmony-slice.mjs` 机械排除 mode=runner 的非切片 case（对 `--case cast-syntax`
给出同样的 FAIL，属既有口径），因此本 case 不以它作证据。

判据：`verdict=PASS`、`fidelityPct=100`、`missingScenarios=0`、`totalItems>0`（`NO_ITEMS` 不算通过）。

## 证据边界（重要）

- 期望值**不是**被测实现的输出：`golden.json` 按本 README 的独立推导逐项写出（依据见下表），
  再由 run.mjs 与实测逐项比对；不一致即 FAIL。
- Node 重放只证明 **ETS 语义等价**，不是 ArkTS 运行时等价（PIPELINE 硬性规则 8）。
- 本 case 不新增 §5.1 的 case* 迁移族实例：copy+spawn 走 canonical `cases/_shared/runner.mjs`；
  检查模块命名 `check.ts`、断言助手命名 `record()`，避让尚未存在的 canonical
  （`cases/_shared/replay-harness.ts`、`cases/_shared/assert.mjs`）——命名差异不影响任何判据。
- 时间戳期望按 RFC 1123 文本独立换算：`2025-12-15T07:31:02Z = 1765783862000`、
  `2025-12-01T01:02:03Z = 1764550923000`、`2025-12-02T10:20:30Z = 1764670830000`、
  `2025-12-03T23:59:59Z = 1764806399000`、`2025-12-04T00:00:00Z = 1764806400000`。

## 期望值推导（关键条目）

| 条目 | 期望 | 上游依据 |
|---|---|---|
| `x1[0].fileName` | `dav` | `WebDav.kt:206-207` href 去尾斜杠取最后一段 |
| `x1[0].resourceType` | `<D:collection/>` | `WebDav.kt:222` `resourcetype.html().trim()`（本端取标签内源码，见偏差 1） |
| `x1[1].lastModify` | `1764550923000` | `WebDav.kt:230-238` RFC_1123_DATE_TIME -> epoch 毫秒 |
| `x3[1].lastModify` | `1764806399000` | 同上；该条曾被写成 `1764796799000`（差 1/9 天，手算进位错），首轮比对 FAIL 后按实测复算修正 |
| `x2[1].displayName` | `备份.zip` | `WebDav.kt:210-214` displayname 非空则 `decodeForPath` |
| `x3[1].fileName` | `三体_刘慈欣.json` | `WebDav.kt:118-155` 百分号转义 UTF-8 解码 |
| `x4[0].displayName` | `backup with space.zip` | `displayname` 为空白 -> `takeIf { isNotEmpty }` 不成立 -> 回落 fileName |
| `x4[0].size` / `lastModify` | `0` / `0` | `WebDav.kt:225-238` `toLong()` / 日期解析失败 -> runCatching -> 0 |
| `x4[1].hrefDecoded` | `/dav/backup&co.zip` | `&amp;` 是文本实体（解码），`%` 才是转义 |
| `x5/x6/x7.count` | `0` | `WebDav.kt:203-208` 解析不出 response -> emptyList |
| `method.propfind.isStandard` | `false` | `@ohos.net.http.d.ts:1927-2012` 枚举无 PROPFIND -> 走 `customMethod`（`:401-416`） |
| `method.standardCount` | `9` | 同上枚举成员数 |
| `alpha.sorted` | `backup1.zip,backup2.zip,backup10.zip` | `AlphanumComparator.kt:25-37` 数字块按长度再逐位比 |
| `alpha.upper-first` | `true` | `AlphanumComparator.kt:39` 非数字块按 UTF-16 码元序，`Z` < `a` |

`totalItems=123`：4 个双条目 fixture ×19 + 3 个空 fixture + 解码 6 + 日期 4 + isDir 4 + 方法 23 + 自然序 7。

## 固定产物 sha256（本次读数，2026-12-15）

```text
entry/src/main/ets/help/http/OhosHttpMethod.ets   f457a2f686d27895510fc44c365b599b8331eda4aae904340b69c88e9b2fa022
entry/src/main/ets/help/webdav/WebDavXml.ets      7649a564f9032b215c670bc5c98b50ff12e586c5342e6f57e954d5f60b7e0d67
entry/src/main/ets/utils/AlphanumComparator.ets   d9ae96cd07dc725934cf1e4ab9703c6feb8ab12402441f3ea776966e0374c0fe
cases/webdav-multistatus/check.ts                 91bab933b9acb869019443b3c54c0478d701f00fca7515317a40d997f3313c06
cases/webdav-multistatus/replay-plan.json         08108d8b6ecc54467bd761509bbcd4fd2d5a1249715e7f000f1619a6c02ef3ab
cases/webdav-multistatus/fixtures.json            327278eda75ac70598a02609e1393e9d9152d868bc1e41a9756da7e7cd031e5f
cases/webdav-multistatus/golden.json              b5d0a8a467ae845ad65408e15f443329d7b35bb8157df7a5245e42a87965a526
```

复算：`sha256sum <上列路径>`；任一条不一致说明被测物或语料已被改动，须重跑本 case 并核对期望值。

## 两处已知偏差（都由 `WebDavXml.ets` 文件头登记）

1. `resourceType` 取 `<resourcetype>` 标签内源码 trim，而不是 Jsoup `html()` 的规范化输出；
   唯一用途是 `isDirResource` 的 `contains("collection")`。
2. 文本走自实现的「实体解码 + 空白折叠」，与 Jsoup `Element.text()` 对 ASCII 文本同值，未覆盖
   `U+3000` 等全角空白的 Jsoup 特例。

## 不在本 case 覆盖范围

网络请求本身（PROPFIND/MKCOL 的真实往返、401/207 真实响应、下载落盘、恢复链）需要设备或真实
DAV 服务，属未验证项：`WebDav.check/exists/listFiles/makeAsDir/downloadTo` 的 HTTP 行为、
`AppWebDav.getBackupNames/lastBackUp/backUpWebDav/restoreWebDav` 与 `WebDavBackupRepository`
四方法的端到端读数都**没有**本 case 的证据。
