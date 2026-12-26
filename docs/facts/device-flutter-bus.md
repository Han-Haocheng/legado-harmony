# 设备实测：Flutter 桥接总线 B0（容器页首帧 / bus 数据链路 / capabilities 对账 / 默认入口回归）

树 sha：`feat/issue-511-flutter-bus-b0 @ 7224d37`（全 sha `7224d37eefcb96adbdf4eea9c4ee509a3eddd53c`，经 PR #512 合入 main `78613ba`）｜日期：2026-12-16（点检 15:39–15:58 CST）｜状态：**实测**（本机模拟器一次装机 + 两类启动；③ 的名称级 diff 有 VM 工具局限，见 §3「局限」，如实登记不冒进）｜设备：`127.0.0.1:5555`，`emulator 7.0.0.130(SP8DEVC00E999R4P11)`（API 26）｜bundle：`io.legato.kazusa`｜取证方式：`hdc install -r` / `aa start` / `uitest dumpLayout` / `snapshot_display` / `hilog -x` / RDB 三件套直拉 + 本地 `sqlite3 -readonly` / Dart VM service（`hdc fport`）

> 本页是 PR #512（issue #511 B0）的设备侧验收，与 `docs/facts/flutter-bus-b0.md`（构建 + 静态读数；该页 §7 第 2 条记「设备侧未跑」）互补：那页的缺口由本页补上。热证据（截图 / dump / hilog / RDB 副本 / VM 探针脚本）在 `.tmp-work/refs/device-flutter-bus/`（`.tmp-work` 已 gitignore，不入库），本页按段摘录关键读数并给路径指针。

## 结论（三项点检）

| 项 | 判据 | 实测读数 | 判定 |
|---|---|---|---|
| ① 首帧出图 | UiTest 找 `id=flutterHostReadout` 存在且非空 | **该 id 不进 uitest dump**（lay1/2/3 三次 dump 全树 grep 均 0 命中，见 §2）。兜底读数：容器页截图顶部渲染 `bus=ready viewId=oh_flutter_1 bus ready`，与 `FlutterHostPage.ets:56` 模板 `'bus=' + bootPhase + ' viewId=' + viewId + ' ' + detail` 逐字一致（bootPhase=ready / viewId=oh_flutter_1 / detail='bus ready'）；hilog `FlutterHostPage: boot ready, viewId=oh_flutter_1`（15:41:05.049） | 真（兜底口径：截图 + 模板逐字比对 + hilog） |
| ② bus 数据链路 | phase ∈ {ready, connected}；caps 数；registry drift=0；shelf.listBooks 与书库实况一致 | Dart 侧 `Key('busReadout')`（`main.dart:106`，dump 内可断言的 Text 节点）text=`phase=ready caps=23 registry ok`：相位 ready ✓、caps=23 ✓、drift=0 ✓；`shelf.listBooks` 返回 0 行（页面空态分支渲染「书架为空（bus 已通）」），RDB 对账 **books=0 / book_groups=0** → 0 行 == 0 行一致；0 行无可比字段，`Book[]` 结构契约由 `ShelfMethods.ets:18-19` 与 `bus_registry.g.dart:21` 声明 | 真 |
| ③ capabilities 逐项一致 | 运行时返回 23 条且与 `flutter_module/lib/bus/bus_registry.g.dart` 逐项一致 | 运行时 23 条三处独立读数一致：Dart 回包计数（caps=23）+ hilog `LegadoBus: registry installed: 23 methods` + `LegadoBus: bus attached (23 capabilities)`（均 15:41:03.387）；逐项一致 = 设备端 `registryDrift()==[]`（readout 尾段 `registry ok`；比对逻辑 `bus_client.dart:108-120`，live 名称集 vs `kBusRegistry` 名称集双向比对，missing-on-device / not-in-registry 两向差均为 0）+ 本地 `node scripts/gen-flutter-bus.mjs --check` → `[gen-flutter-bus] check OK registry=23 methods` | 真（名称级逐项；字符级 diff 受 VM 工具局限，见 §3） |

默认入口回归（不带 `--ps`）：`aa force-stop` 后冷启动，`pages/Index` 正常渲染（顶栏「书架 / 全部」、空态文案「书架还空着，先去发现或搜索添加书籍吧」、「添加书籍」Button、底部 书架·发现·订阅·我的 四 Tab）——**无回归**。

## 1 设备与环境

| 项 | 值 | 取证方式 |
|---|---|---|
| 设备 | `127.0.0.1:5555`（本机模拟器，真机 BKY-W10 本轮不用） | `hdc list targets` → `127.0.0.1:5555` |
| 系统 | `emulator 7.0.0.130(SP8DEVC00E999R4P11)`、API `26` | `param get const.product.software.version / const.ohos.apiversion`（2026-12-16 实测；比 device-verified.md 时代的 107 已升级） |
| HAP | `/mnt/d/Project/legado-harmony/.agents/worktrees/bus-b0/out/legado-3.26.68-main-7224d37.hap`，sha256 = `d56da0c79611888b798bfeac69d7985bd6db3bfd5ef7407b9c856d996c9d2e5a`（前缀 `d56da0c79611888b798bfeac69d7985b` 装前核对 ✓） | `sha256sum` |
| 安装 | **未签名 HAP 直接 `hdc install -r` 成功**（未走签名流程）；`bm dump -n io.legato.kazusa`：versionName=`3.26.68`、versionCode=`32668`、appSignType=`none`、appProvisionType=`debug`、abilities = EntryAbility + LayoutProbeAbility | `hdc install -r` → `install bundle successfully` + `bm dump` |
| 启动 | `aa start -a EntryAbility -b io.legato.kazusa --ps flutterHost 1` → `start ability successfully`；hilog `DartMessenger --> Setting handler for channel 'legado/bus'` 与 `'legado/bus/events'`（15:41:03.387）证明两通道都挂上 | `aa start` + `hilog -x` |
| Dart VM service | `The Dart VM service is listening on http://127.0.0.1:44425/rTrJIAEEU-0=/`（15:41:03.259，debug kernel） | hilog `XComFlutterOHOS_Native` 行 |

## 2 ① 首帧出图：id 不进 dump 的原始证据与兜底链

原始证据（三次 dump 全树 grep，不是只查一次）：

```
hdc shell uitest dumpLayout -p /data/local/tmp/lay{1,2,3}.json   # 15:41 / 15:42 / 15:54 三次
grep -c flutterHostReadout lay2.json → 0    grep -o 'bus=[a-z]*' lay2.json → 空    grep -c 'viewId' lay2.json → 0
```

即：本机 uitest 对该 Flutter XComponent 混合树**不导出原生 Row（`FlutterHostPage.ets:62` `.id('flutterHostReadout')`）**。dump 里窗口 70 的实子树只有 `Column → __Common__ → Stack → XComponent(id=oh_flutter_1)`，其余是 Flutter 语义镜像节点（opacity=0.000000 的虚拟 View）。这是抓取器局限，不是应用缺陷——**兜底口径**如下，三条独立证据同指一个结论：

1. **截图逐字比对**：`flutter-host-b0.jpeg`（1280×2832，sha256 `a1c5a5d16b88…`）顶部渲染 `bus=ready viewId=oh_flutter_1 bus ready`，与源码模板逐字一致（`bootPhase`/`viewId`/`detail` 三个变量值都能对上 `aboutToAppear` 的赋值：ready / oh_flutter_1 / 'bus ready'）。
2. **hilog 生命周期**：`boot ready, viewId=oh_flutter_1`（15:41:05.049）与画面读数一致；无 `boot failed` 行。
3. **同页 Dart 侧读数句柄在 dump 里可断言**（uitest 能读到 Flutter 语义镜像）：Text 节点 text=`phase=ready caps=23 registry ok`，bounds `[56,433][731,489]` ⊂ 应用窗口 windowId=70 实区域 `[0,137][1280,2832]`（节点高 56px，非整窗带）；同页 `书架 · Flutter bus B0` 标题 `[56,258][785,356]`、空态文案 `[391,1632][888,1702]`。

## 3 ② 数据链路 + ③ capabilities 对账

**② RDB 对账**（口径承 `device-db-assertions.md`：三件套一起拉、本地 `sqlite3 -readonly`、设备端 sqlite3 直查不可用）：

```
D=/data/app/el2/100/database/io.legato.kazusa/entry/rdb
hdc file recv $D/legado.db $D/legado.db-wal $D/legado.db-shm   # 835,584 / 436,752 / 32,768 B
sqlite3 -readonly legado.db 'select count(*) from books'       → 0
sqlite3 -readonly legado.db 'select count(*) from book_groups' → 0
```

bus 侧 `shelf.listBooks` 返回空列表（`main.dart:113` `_books.isEmpty` 分支渲染「书架为空（bus 已通）」，phase==ready 才出这句）→ **bus 0 行 == RDB 0 行**。书架 0 行，字段级取值无可比对行数（如实退化）：`Book[]` 行结构由 `ShelfMethods.ets:18-19`（`row.set('name'…)/('author'…)`）与 `bus_registry.g.dart:21`（`shelf.listBooks → Book[]`）声明，本轮未证。

**③ 逐项一致**：注册表 23 条 = 内建 2 + RPC 订阅 2 + shelf 8 + settings 10 + app 1（`bus_registry.g.dart` L6–L28 逐条在场）。设备端运行时对比（drift）是 B0 自带机制：Dart `registryDrift()` 在设备上取 `bus.capabilities` live 名称集与生成表 `kBusRegistry` 名称集做双向差（`bus_client.dart:108-120`），本轮差为空（readout 尾段 `registry ok`）；本地再以 `node scripts/gen-flutter-bus.mjs --check` 复核生成文件与 `bridge/methods/*.ets` 真源一致（`check OK registry=23 methods`）。

**局限（如实登记，不冒进为字符级证明）**：试图经 VM service 从设备内存逐名枚举注册表失败——`hdc fport tcp:14442 tcp:44425` 后 `getVM` 正常（isolate main `isolates/3402935546105879`，libraries 765，能定位 `package:flutter_module/bus/bus_registry.g.dart`），但 `evaluate` 报：

```
{"error":{"code":113,"message":"Expression compilation error",
 "data":{"details":"_compileExpression: No compilation service available; cannot evaluate from source."}}}
```

`getLibrary` 报 `{"error":{"code":-32601,"message":"Method not found"}}`。即本机 flutter_ohos embedding 的 VM service 无表达式编译服务、未实现 getLibrary，名称级逐项比对只能落在「设备端 drift==[] + 双侧计数 23 + 本地 --check OK」三条上。

## 4 默认入口回归（不带 --ps）

```
hdc shell aa force-stop io.legato.kazusa   # bare 'force-stop' 不是 shell 二进制，须走 aa 子命令；pidof 复核为空
hdc shell aa start -a EntryAbility -b io.legato.kazusa        # 不带 --ps
```

dump（lay-index.json）：`pages/Index` 渲染 顶栏「书架 / 全部」、空态文案「书架还空着，先去发现或搜索添加书籍吧」、「添加书籍」Button、底部 Tab 书架/发现/订阅/我的 —— 既有 ArkTS 入口**无回归**（容器仍为 opt-in：不带 `flutterHost=1` 不进 FlutterHostPage）。

## 5 可复算命令与证据指针

热证据目录：`.tmp-work/refs/device-flutter-bus/`（不入库）：`README.md`（读数汇总）、`first-frame.jpeg` / `flutter-host-b0.jpeg` / `default-index.jpeg`（截图）、`lay1/2/3.json` + `lay-index.json`（dump）、`hilog-launch.log`（启动窗口 480 行）+ `hilog-bus-tags.log`（LegadoBus 关键行）、`db/legado.db{,-wal,-shm}`（RDB 副本）、`vm_eval.py` / `vm_walk*.py`（VM 探针与原始报错）。装机与启动命令见 §1 表；§3 的 RDB 与 --check 命令可直接复算。

## 6 失效范围

- 读数只覆盖 `emulator 7.0.0.130`（API 26）单机一次会话；真机、多设备、多用户（`el2/<userId>` 非 100）路径未抽样。
- ① 的兜底口径依赖「截图 + 模板逐字比对 + hilog」三条证据链；若后续 SDK 让 uitest 导出该原生 Row 的 id，可升级为 dump 直断言，届时新读数另起小节（本页树 sha 与读数不随 HEAD 改写）。
- ③ 的字符级逐项 diff 依赖 flutter_ohos embedding 的 VM service 能力变化；若后续版本补上 evaluate/getLibrary，可把 §3 局限升级为全列表 diff。
- RDB 对账按「拉取时刻」快照；书架 0 行是本次点检的数据前提，与 device-shelf-check.md 的空架口径一致。
