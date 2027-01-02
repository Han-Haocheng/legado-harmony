# backup-import-restore-payload —— #804 backup.import 回传 RestorePayload（落库恢复链契约）

来源：issue #804（R8 O-R8-5，4b/4c 契约链断裂）；基线 `origin/main` = `6312143`（2027-01-03）；上游 pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。

## 被测物（产品真身）

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/bridge/methods/BackupMethods.ets` | `backup.import` 回传统一投影（既有字段不变）并追加向后兼容 `restorePayload`；`backup.restore` 的 RestorePayload 校验/归一/落库入口（既有 fail-closed 不放宽） |
| `docs/flutter-contract-requirements.md` | `backup.import` / `backup.restore` 两行说明（restorePayload 十键、取消态 null、presentFiles 口径、registry 计数不变） |
| `flutter_module/lib/bus/bus_registry.g.dart` / `bus_typed.g.dart` | 生成器产物（未改；只读对账 spec 与 typed 返回 Map / payload 入参） |

## 契约形状与兼容性

- `backup.import` 返回对象新增字段 `restorePayload`，形状与 `backup.restore` 的 `payload` 完全一致：
  `books` / `bookmarks` / `markings` / `groups` / `bookSources` / `rssSources` / `replaceRules` / `txtTocRules`（实体数组，经 JSON 往返转成 bus Map/数组） + `readConfig`（对象或 null） + `presentFiles`（string[]）。
- 取消态返回 `restorePayload: null`（不伪造空 payload；Flutter 可据此不调用 restore）。
- `presentFiles` 口径：zip 取实际解析成功的包内条目 `data.files`（与 ArkTS `BackupRouteScreen.doImportAndroid` 的 `new Set<string>(data.files)` 一致）；json 旧单文件备份取 `[bookmark.json, replaceRule.json, readConfig.json]`（旧 doImport 写这三类）。
- 既有投影字段 `cancelled/format/files/skipped/unsupportedFiles/counts/version/exportedAt` 全部保留、语义不变；`backup.restore` 未改动，缺键 / 坏类型 / `presentFiles` 非法仍 fail-closed。
- registry 计数不变：本卡不新增/改名方法，`gen-flutter-bus.mjs --check` 通过；`backup.import` 的 typed 返回仍是 `Map<String, Object?>`，Flutter 可直接读取 `restorePayload` 并作为 `backup.restore` 的 payload 回传。

## 证据边界（不许夸大）

- **无 golden / 无 fidelity**：本 case 断言的是 bridge 契约字段 / 形状 / 同步口径（控制层契约面），不是 1:1 数据层/模型层等价性证据；`RestoreDataParser` / `Restore.apply` 的等价性在既有 `backup-restore-repository` / `webdav-backup-chain` / `restore-transaction-injection` 等 case。
- **源级断言，不执行产品 .ets**：`verify.mjs` 去注释后匹配接线/键集合/helper 单源/失败兜底/生成物与文档字符串，不证明 ArkTS 运行时行为等价（PIPELINE 硬性规则 8），也不证明设备上的选文件/解压/落库链路。
- **未改 flutter_module**：Flutter `backup_page.dart` 仍保留其不可用说明卡；本卡只补 ArkTS 契约缺口，页面接线由后续任务处理。
- **未验证项**：未做真机/模拟器点检；`backup.import` 用真实 .zip/.json 走 picker 后的 `restorePayload` 大对象经 MethodChannel 往返与 `backup.restore` 落库读数未在设备上观测（需 device 角色后续补）。

## 复现

```bash
node cases/backup-import-restore-payload/prepare.mjs
node cases/backup-import-restore-payload/verify.mjs --json
node scripts/gen-flutter-bus.mjs --check
node scripts/gate-harmony-slice.mjs --case backup-import-restore-payload --no-cache --json
```

判据：prepare exit 0（产品 sha 钉一致）；verify exit 0、`total=26 / passed=26 / failed=0 / scenarios=7`；`gen-flutter-bus --check` rc=0（registry=142）；门禁 `pass=true`、`fail=0`、`skip=0`。

## 固定产物（sha256）

| 文件 | sha256 |
|---|---|
| `cases/backup-import-restore-payload/case.json` | `775456caad0abd728941655079b66e6538e289a7c7b17c7f2a26a285daf89c8d` |
| `cases/backup-import-restore-payload/prepare.mjs` | `85c3e547aef558081959a957a9f801915989de947d182291143d9fb172e760e6` |
| `cases/backup-import-restore-payload/verify.mjs` | `22a23c0fdfddfbfedc259667156507b3c5ca0d93a3bb4cf00a1c8c6845525fdc` |
| `entry/src/main/ets/bridge/methods/BackupMethods.ets` | `991719b68c1c37ae3412f98d7f4b035e3a1b1e06301e99d34b44adc572c95b4c` |
| `docs/flutter-contract-requirements.md` | `16cd4cae441efbeec54b5ce7ef525e2c44d3e209f182d24a832fe8d946a81e57` |

上表锁的是被测物与 harness 本体；`prepare.mjs` 同步钉住 `BackupMethods.ets`（`assertProductPins`，钉形①），产品漂移即 fail-closed 退 2。

## 断言结构（7 场景 26 项）

| 场景 | 断言内容 |
|---|---|
| s1 投影接线 | 取消态 `restorePayload=null`；zip/json 投影追加对应 builder；两个 builder 恰好写 RestorePayload 十键；既有 8 个投影字段保留 |
| s2 zip presentFiles | `presentFiles` 取 `data.files.slice()`；九类实体（含 readConfig）各走 `entityBusValue` |
| s3 json presentFiles | `presentFiles` 固定旧备份三类文件名；书签/规则/排版有值，其余六类空数组 |
| s4 转换单源 | `plainJsonToBusValue` 递归 Array/对象→BusMap；`entityBusValue` 走 JSON 往返不手写字段表；四个 helper 各定义一次 |
| s5 restore fail-closed | presentFiles 缺键/非数组/非字符串、数组字段非数组、readConfig 坏类型、payload 非 Map、handler 走 BUS_BAD_REQUEST 全部仍在 |
| s6 形状对账 | `restorePayloadOf` 读入键 = zip/json 产出键（十键集合一致）；books 先于 markings 读入 |
| s7 注册表与文档 | 方法数=生成物条数；backup.import/restore 的 params/returns 与 `bus_registry.g.dart` 同步；typed 生成物签名；契约文档两行新口径在场 |

## 未覆盖（登记，不阻塞）

- golden / fidelity：bridge 契约无上游可执行产物，不产 golden。
- 整树 reach / build / 设备点检：由 Lead/device 在唯一构建树与设备车道执行（本 case 不替代）。
- Flutter 页面消费 `restorePayload` 调用 `backup.restore`：`flutter_module/**` 不在本卡写域，未改动。
