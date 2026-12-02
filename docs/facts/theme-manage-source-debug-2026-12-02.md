# 主题管理 / 书源调试 / 回归 设备点检（2026-12-02）

- 树 sha：`51a3c60`（分支 `feat/ui-batch3`，PR #60）
- 日期：2026-12-02 21:09–21:24（模拟器 `127.0.0.1:5555`，hdc 3.2.0f）
- 状态：**实测（模拟器）**
- 被测包：`entry/build/default/outputs/default/entry-default-unsigned.hap`（Lead 用 `hdc install -r` 安装，本轮**未 uninstall**，数据保留）
- 原始输出：`.tmp-work/device-check/ui/*.json`（每次 dumpLayout）、`.tmp-work/device-check/appfreeze-*.log`（faultlog 拷出）、`.tmp-work/device-check/theme-save2.jpeg`（保存弹窗截图）

## 结论先行

| 项 | 结论 | 关键读数 |
|---|---|---|
| A1 保存当前主题 | **失败（应用 appfreeze）** | 3 次点击 → 3 份 `THREAD_BLOCK_6S` faultlog；`files/saved_themes` 仍 `total 0` |
| A2 manifest 内容 | 不可执行 | 无 `theme_*` 目录可读 |
| A3 重名追加 | 不可执行 | 同上 |
| A4 应用主题改 preferences | 不可执行 | 无已保存主题可应用 |
| A5 删除 | 不可执行 | 同上 |
| B1 调试页打开 | 不可执行（缺书源数据） | `book_sources=0`，书源管理页「还没有书源」 |
| B2 开始调试出日志 | 不可执行 | 同上；未造书源凑数据 |
| C1 冷启动书架 | 通过 | 书架有 `book`；`books=1 / chapters=766` |
| C2 阅读页渲染/退出 | 通过 | 章节标题 `part.2 柚子小姐有了一个大胆可行的想法`、内容简介正文文本；返回后回书架且有书 |

## A 主题管理（#78）

### A1 保存当前主题 —— 失败

入口链（全部用 dumpLayout 逐级确认过）：

```
我的(1129,2564) → 设置(628,1974) → 外观(628,1531) → 主题管理(628,2312)
→ 保存当前主题(628,814) → 输入名 t2 → 保存(1121,1187)
```

**现象**：每次点「保存」，主线程卡住 ≥6 s，系统落一份 appfreeze，对话框不关闭、不产生目录。

```
$ hdc -t 127.0.0.1:5555 shell "ls -t /data/log/faultlog/faultlogger | head -3"
appfreeze-io.legato.kazusa-20020063-20261202211740477.log
appfreeze-io.legato.kazusa-20020063-20261202211257699.log
appfreeze-io.legato.kazusa-20020063-20261202211140870.log

$ grep -E 'Reason:|Fault time:|Current Running' appfreeze-...211740477.log | head -3
Reason:THREAD_BLOCK_6S
Fault time:2026/12/02-21:17:37
 Current Running: start at 2026-12-02 21:17:32.579, Event { task name = MMITask, caller = [deamon_io_waiter.cpp(HandleFileDescriptorEvent:211)] }

$ hdc -t 127.0.0.1:5555 shell "ls -lR /data/app/el2/100/base/io.legato.kazusa/haps/entry/files/saved_themes"
/data/app/el2/100/base/io.legato.kazusa/haps/entry/files/saved_themes:
total 0
```

**对照测试（排除输入注入问题）**：同屏「取消」(910,1187) 点击立即生效、且不产生新 faultlog；说明 uitest 注入与按钮点击链路正常，卡点在「保存」处理本身。

**定位判断**：保存走 `ThemePackageStore.saveCurrent`（`ui/config/themeManage/ThemePackageStore.ets:200-233`），全程在 UI 线程做同步文件 IO
（`createFolderIfNotExist` / `writeTextAtomic` / `copyFileAtomic`）。主线程卡在文件 IO 等待，与该实现一致；
但**是否为死循环未能证实**（faultlog 只给到 MMI 任务，没有 ArkTS 调用栈）。建议实现方在线程卡死时用 DevEco 抓 ArkTS 栈再定。

### A2–A5 —— 不可执行

A1 没有产物（`saved_themes` 为空），A2 无 manifest 可读、A3 无同名目录可追加、A4 无主题可应用、A5 无目录可删。
**不伪造已保存主题来凑 A2–A5。**

## B 书源调试（#46）—— 不可执行（缺书源数据）

```
$ sqlite3 legado.db "select count(*) from book_sources;"   → 0
书源管理页 dump：「还没有书源，点右下角「+」新建或从「更多」导入」
```

行菜单需要「某源行」，当前无源 → B1（调试页打开）与 B2（开始调试出日志）都不可执行。
**未新建书源凑数据。**

静态接线证据（只作定位，不作设备证据）：`BookSourceManageView.ets:421` 有 `MenuItem({ content: '调试' })`、`:71` 注释「打开书源调试页」；
`ui/book/source/debug/BookSourceDebugScreen.ets` 存在，注释标 `[x] 1 开始调试 / [x] 2 停止调试`。

## C 回归

- **C1 通过**：冷启动后书架 dump 含 `book`、`开了本新书~有兴趣的话看看呗`；三件套拉库 `books=1 / chapters=766`（21:18 复测）。
- **C2 通过**：点书 → 阅读页出现 返回/书签/划线/目录/设置；翻页后 dump 取到章节标题 `part.2 柚子小姐有了一个大胆可行的想法` 与内容简介正文（`穿越者苏柚子…`）；点返回后回到书架、书仍在。
- **C3**：本轮失败项只有 A1（见上）。


## 修复后复验（2026-12-02 21:27–21:34）

- 树 sha：`055438e`（feat/ui-batch3，修复版以 `install -r` 装入，未 uninstall）
- 现象：**A1 仍然失败**，但这次有阶段探针，能定位到具体语句。

```
$ hdc -t 127.0.0.1:5555 shell "hilog -r"   # 点「保存」前清缓冲
$ hdc -t 127.0.0.1:5555 shell "hilog" | grep ThemeManage:save
12-02 21:29:08.672 28008 28008 I A03d00/JSAPP: [ThemeManage:save] phase=export.begin name=t5
12-02 21:29:08.672 28008 28008 I A03d00/JSAPP: [ThemeManage:save] phase=export.done ms=0
12-02 21:29:08.672 28008 28008 I A03d00/JSAPP: [ThemeManage:save] phase=enter name=t5
（此后无任何 phase，直到 21:29:13 faultlog）
```

**最后一条 phase = `enter`**。按代码，`enter`（ThemePackageStore.ets:217）与 `name`（:219）之间只有一条语句：

```
:218  const unique: string = this.uniqueName(displayName);
      → savedThemeDirName(name)（纯字符串）
      → exists(dirName) → FileUtils.exist(absDir) → fs.accessSync(path)   （utils/FileUtils.ets:160-167）
```

即卡点在 **同步查重 `fs.accessSync`**（UI 线程上一个不返回的文件系统调用）。

faultlog（21:29，本次）：

```
Reason:APP_INPUT_BLOCK
Fault time:2026/12/02-21:29:13
 Current Running: start at 2026-12-02 21:29:08.669, Event { task name = MMITask,
   caller = [deamon_io_waiter.cpp(HandleFileDescriptorEvent:211)] }
EVENTNAME = THREAD_BLOCK_3S   /   this thread has blocked 3000ms.
```

目录读数：`files/saved_themes` → `total 0`（保存后仍空）。

### 结论与建议

- A1 仍未修好：`export` 已让出主线程（`export.done ms=0` 说明 export 不再是瓶颈），**卡点前移到 `enter` 之后的第一条同步 IO —— `uniqueName` 里的 `fs.accessSync`**。
- 建议：① 在 `:218` 前后各加一条探针（`before-name` / `after-name`）把范围钉死到 `fs.accessSync`；② 查重同样挪出 UI 线程或改成异步 `fs.access`；③ 若 `fs.accessSync` 本身在沙箱路径上就会挂，需要换成 `fs.access` 异步或先 `ensureRoot()` 再试。
- A2–A5：仍因 A1 无产物而不可执行。
- B 组：`book_sources=0`，未导入真实书源，**未验**（不造数据）。


## 修复后复验 · 第三轮（2026-12-02 21:36–21:45，异步化版本）

- 代码状态：HEAD `055438e`，但**异步化改动未提交**（`git status` 显示 `M entry/src/main/ets/ui/config/themeManage/{ThemeManageScreen,ThemePackageStore}.ets`），设备包按工作区构建；引用本页时连「工作区未提交」一起引用。
- 判据归属：**② 停在 `before-name`**（不是 ① 走完，也不是卡在别的 fs 段）。

### 完整 phase 序列（清缓冲后点一次「保存当前主题」，名字 t7）

```
[ThemeManage:save] phase=export.begin name=t7
[ThemeManage:save] phase=export.done ms=0
[ThemeManage:save] phase=enter name=t7
[ThemeManage:save] phase=before-name
（此后 5 分钟无 after-name / 无 failed / 无 done）
```

### 关键差异：这版**不再冻结**，但也不出结果

- `ls -t /data/log/faultlog/faultlogger | head -1` → `...20261202212916747.log`，即 21:29 那份旧记录之后**没有新 faultlog**；
- 应用进程在跑（`ps`：`20020063 5448 ... 21:36:51 io.legato.kazusa`）；
- 保存对话框点「取消」立即关闭、页面可继续操作 → **5 秒内可交互：成立**；
- 产物仍为 0：`files/saved_themes` → `total 0`，页面「已保存主题（0）」。

即：卡死（THREAD_BLOCK_6S）已修掉，但保存流程**静默挂起**——不再有 `after-name`。

### 卡点语句（代码，工作区版本）

```
ThemePackageStore.ets:302  trace('before-name')
:303                       const unique = await this.uniqueName(displayName)
   → :188  await pathExists(absDir(...))   // pathExists = await fs.access(path) + try/catch（:124-134）
```

`fs.access` 的 Promise 形态对「不存在的路径」在本设备上**既不 resolve 也不 reject**，所以 `await` 永远不返回：
日志停在 `before-name`，UI 线程空闲（因此不再有 appfreeze），`catch` 也不触发（因此没有 `failed`）。

### 对照实验（hdc 侧写同路径）与结论

```
$ hdc -t ... shell "ls -ld .../haps/entry/files .../files/saved_themes"
drwxrwx--- 4 20020063 20020063 4096 2026-12-02 21:10 .../files
drwxrwxrwx 2 20020063 20020063 4096 2026-12-02 21:10 .../files/saved_themes

$ hdc -t ... shell "echo hi > .../files/probe.txt; echo rc=\$?; ls -l .../files/probe.txt"
/bin/sh: can't create .../files/probe.txt: Permission denied
ls: .../files/probe.txt: No such file or directory

$ hdc -t ... shell "echo ok > /data/local/tmp/probe.txt; echo rc=\$?; ls -l /data/local/tmp/probe.txt"
rc=0 ; -rw-r--r-- 1 shell shell 3 ... /data/local/tmp/probe.txt
```

判定：hdc 侧被 **权限** 挡住（`files` 是 `drwxrwx---`、属主 app uid 20020063），**不是设备挂起**——错误立即返回。
因此这条对照**不能**证明「app 沙箱路径写不了」，只能证明 shell uid 无权写。反证 app 侧可写：`saved_themes`（21:10）与 `books`（18:24）都是 app 自己建的，
说明应用对 `files/` 有写权限 → 排除「环境写不了」。

### 建议（给实现方）

1. 把 `pathExists` 从 `await fs.access(path)` 换成 `await fs.stat(path)`（或 `fs.lstat`）——`access` 在这台模拟器上对 ENOENT 不返回，是本轮唯一没走过的语句；
2. 给 `pathExists` 包一层超时（如 `Promise.race` + 2s），超时按「不存在」走并记 `phase=name.timeout`，这样即使平台不返回，保存也能继续到 `mkdir`；
3. 修完先提交再打板，否则设备包与 `git rev-parse --short HEAD` 对不上（本轮就是这种状态）。


## 修复后复验 · 第四轮（2026-12-02 22:40–23:08，withTimeout + fs.stat 版）

- 树 sha：`6b3c7c7`（feat/ui-batch3，代码已提交，设备包与 sha 一致）；HAP `67479218 B / 22:39`
- 模拟器：宿主侧此前已停，本轮用 `/opt/deveco-sdk/emulator/Emulator -start 'Pura 90 Pro' -instancePath /opt/deveco-sdk -imageRoot /opt/deveco-sdk -noWindow` 后台拉起；
  该命令回报 `this emulator instance is already running`（实例锁判定），但 **15 s 内** `hdc list targets` 出现 `127.0.0.1:5555`，随后 `hdc install -r` 成功。
- 判据：**A 支通过**（`phase=done` + 页面计数 + 副标题可读）。

### A1 通过 —— 完整 phase 序列（清缓冲后点「保存当前主题」，名字 t7）

```
22:49:00.106 phase=export.begin name=t7
22:49:00.107 phase=export.done ms=1
22:49:00.107 phase=enter name=t7
22:49:00.107 phase=before-name
22:49:00.107 phase=name.check path=/data/storage/el2/base/haps/entry/files/saved_themes/theme_t7
22:49:00.111 phase=name.result value=free dir=theme_t7
22:49:00.111 phase=after-name unique=t7 ms=4
22:49:00.115 phase=mkdir .../theme_t7 ms=8
22:49:00.116 phase=sources count=17 ms=9
22:49:00.119 phase=manifest .../theme_t7/manifest.json assets=0 totalMs=12
22:49:00.119 phase=list.begin
22:49:00.121 phase=list.done n=1 legacy=0
22:49:00.125 phase=done totalMs=19
```

- 页面：`已保存主题（1）`；条目副标题 `appTheme=0 · paletteStyle=tonalSpot · fontScale=10 · 资源 0 项`（= manifest 已落盘并被解析）。
- **期望序列里缺的 phase**：`asset#N` 一条都没有。原因：`sources count=17` 但 17 个源 `sourcePath` 全为空，代码在 `trace` 之前 `continue`，所以既无 `asset#N` 也无 `asset.skip`（`manifest assets=0` 与之一致）。`asset.skip` 分支本身未被本场景覆盖。
- 无新 faultlog（最新仍是 `...20261202212916747.log`，21:29）；进程存活 `20020063 3520 22:46:15`；保存弹窗点「取消」立即关闭（dump 中 TextInput 消失）。

### A2 清单字段 vs 设置（抽样 5 键）

`manifest.json` 顶层键：`formatVersion,name,config,assets,coverAlbums,coverSelection`；**`config` 实为 104 键**（UI 文案写「114 个设置键」，差 10，需实现方对齐口径）。

| 键 | manifest | 应用后 preferences | 判定 |
|---|---|---|---|
| themeMode | 2 | `s:2` | MATCH |
| fontScale | 10 | `n:10` | MATCH |
| paletteStyle | tonalSpot | `s:tonalSpot` | MATCH |
| appTheme | 0 | `s:0`（键名 `app_theme`） | MATCH |
| themeColor | 0 | 不存在 | DIFF（未写入 XML） |

### A3 重名「 2」

再存同名 `t7`：`phase=name.check .../theme_t7` → `.../theme_t7+2` → `phase=name.result value=free dir=theme_t7+2 index=2` → `phase=after-name unique=t7 2`。
**目录名是 `theme_t7+2`**（空格按上游 `urlEncode` 编码成 `+`，不是 `%20`）；页面计数 `（2）`，列表出现 `t7` 与 `t7 2`。

### A4 应用主题写设置键

`应用` 后 `preferences/legado_settings`：**键数 10 → 115**（文件 4 341 B → 12 516 B），新增含 `app_theme`、`fontScale`、`paletteStyle`、`themeColor` 等；
`themeMode` 保持 `s:2`（与 manifest 一致）。

### A5 删除

确认行文案 `确认删除？目录与 assets 一起移除`；确认后计数 `（2）→（1）`，剩余条目 `t7 2`。
注意交互细节：动作行「删除」先展开**行内确认行**，其「删除」按钮在 (910,2475)、「取消」在 (1121,2475)——**位置与动作行的「删除」(1121,2475) 重合**，点错会取消。

### 本轮遗留

- `config` 104 键 vs 文案 114 键的口径差；
- `themeColor` 未落入 XML；
- 17 个 asset 源全为空 → `asset#N` 分支本轮未被覆盖（真实资源主题未验）。


## 修复后复验 · 第五轮：asset#N 分支（2026-12-02 23:32–00:05）

- 树 sha：`3200ff6`（feat/ui-batch3，已提交、已 `install -r`）；模拟器 `127.0.0.1:5555`
- 判据：**A 支——asset 分支通过**（同时顺手拿到 C 支原文，见下）

### 资源是怎么造出来的

1. 宿主生成 64×64 PNG → `hdc file send` 到 `/storage/media/100/local/files/Docs/test-bg.png`（**可写**；`/storage/media/100/local/files` 本身 `Permission denied`，`Documents` 目录也不可建，只有 `Docs/` 能落文件）。
2. 但把 `bgImage` 设成媒体 URI 只会命中 `asset.skip`（非沙箱路径），所以改走**导入设置快照**：
   用上一轮拉回的 `manifest.json` 的 `config`（104 键）造 `snapshot-bg2.json`，把 `bgImageLight` 指向**沙箱内已存在的文件**
   `/data/storage/el2/base/haps/entry/files/saved_themes/theme_t7+2/manifest.json`；
   `hdc file send` 到 `Docs/` → 主题管理 → 导入设置快照（.json）→ 浏览 → 我的手机 → 选中 → 完成。
3. 落盘读数：`preferences/legado_settings` 出现
   `<string key="backgroundImage">s:/data/storage/el2/base/haps/entry/files/saved_themes/theme_t7+2/manifest.json</string>`
   （键名是 `backgroundImage`，值带 `s:` 类型前缀，total 13 330 B）。

### A 支原文（保存名 t8t9）

```
23:59:50.640 phase=sources count=17 ms=10
23:59:50.641 phase=asset #0 background.light ms=11
23:59:50.646 phase=manifest .../theme_t8t9/manifest.json assets=1 totalMs=16
23:59:50.648 phase=list.done n=3 legacy=0
23:59:50.648 phase=done totalMs=18
```

- **N=1**（`assets=1`），`sources count=17` → 其余 16 个源 `sourcePath` 为空，在 trace 前 `continue`，因此无日志。属正常。
- 设备拉回的 `theme_t8t9/manifest.json`：`name=t8t9`，`assets={"background.light":"assets/background/light.json"}`，`config` 104 键。
- 页面：`已保存主题（3）`。

### C 支原文（同轮前一次，指向已被删除的 `theme_t7`）

```
23:52:21.407 phase=asset.read.failed background.light .../theme_t7/manifest.json e=拷贝失败（copyFile）：... No such file or directory
23:52:21.407 phase=failed step=asset#0 e=无法读取主题资源: .../theme_t7/manifest.json
23:52:21.407 phase=failed step=store.saveCurrent e=保存链路失败（step=asset#0）：无法读取主题资源: ...
```

**行为观察**：旧版对不存在的路径是先 `pathExists` 预检再 `asset.skip` 跳过；本版对不存在路径**直接 copy 并中断整次保存**。
若这是有意收紧（资源缺失即失败），需要在 `docs/known-deviations.md` 记 A/C 类；否则应恢复预检。

### 失败残留（新发现）

那次 `failed step=asset#0` 之前已经 `mkdir theme_t8` 成功，目录留了下来；`list.done n=3` 与页面 `已保存主题（3）`
说明**失败会话留下的空目录会计入已保存主题列表**（本轮成功保存只有 2 个：`t7 2`、`t8t9`）。建议保存失败时回滚目录。

### 三条读数

- 新 faultlog：**无**（最新仍是 `...20261202212916747.log`，21:29）
- 进程：存活 `20020063 25852 23:40:52`
- 取消：保存弹窗点「取消」后 `TextInput` 立即消失（`textinput_after_cancel=0`）

### 缺失 phase

完整序列走完（`export.begin → export.done → enter → before-name → name.check → name.result → after-name → mkdir → sources → asset #0 → manifest → list.begin → list.done → done`），
本轮**无缺失**；`asset.embed.fallback` 未出现。


## 修复后复验 · 第六轮：暂存目录 + rename 转正（2026-12-03 00:10–00:21）

- 树 sha：`1a07012`（feat/ui-batch3，已 `install -r` 装入，未 uninstall）
- 判据：V1 通过 / V2 通过（回滚生效、计数不变、无残留）/ V3 通过

### V1 正常保存（t10）：转正而非直建正式目录

```
00:12:57.452 phase=mkdir tmp=.../theme_t10_1796227977452_539670.tmp ms=12
00:12:57.453 phase=asset #0 background.light ms=13
00:12:57.455 phase=manifest .../theme_t10_1796227977452_539670.tmp/manifest.json assets=1 totalMs=15
00:12:57.455 phase=rename .../theme_t10 ms=15
00:12:57.458 phase=done totalMs=18
```

- 全程**没有** `phase=mkdir .../theme_t10`（正式名只在 `rename` 行出现）✅
- 计数：保存前 `已保存主题（3）` → 保存后 `（4）`，+1 ✅
- 条目副标题：`appTheme=0 · paletteStyle=tonalSpot · fontScale=10 · 资源 1 项` ✅

### V2 失败回滚（t11）：资产指向不存在的沙箱路径

```
00:16:17.779 phase=mkdir tmp=.../theme_t11_1796228177779_373338.tmp ms=3
00:16:17.787 phase=asset.read.failed background.light .../theme_not_exist/x.png e=拷贝失败（copyFile）：... No such file or directory
00:16:17.788 phase=rollback dir=.../theme_t11_1796228177779_373338.tmp ok=true
00:16:17.789 phase=failed step=asset#0 e=无法读取主题资源: .../theme_not_exist/x.png
00:16:17.789 phase=failed step=store.saveCurrent e=保存链路失败（step=asset#0）：...
```

- 计数：失败前 `（4）` → 失败后 `（4）`，**相等** ✅
- 失败后目录枚举（`ls .../files/saved_themes`）：`theme_t10 theme_t10+2 theme_t7+2 theme_t8 theme_t8t9`
  → **没有 theme_t11、没有任何 .tmp 残留** ✅
- 造失败的方式：导入设置快照，`bgImageLight=/data/storage/el2/base/haps/entry/files/saved_themes/theme_not_exist/x.png`
  （导入后 preferences `backgroundImage` 读到该路径，确认生效后才保存）。

### V3 重名与既有主题

- 再存 `t10`：`name.result value=free dir=theme_t10+2 index=2` → `mkdir tmp=.../theme_t10+2_<nonce>.tmp` → `rename .../theme_t10+2` → `done`；
  计数 `（4）→（5）` ✅
- 既有主题仍在：`theme_t10`、`theme_t7+2`、`theme_t8t9` 均在枚举里 ✅

### 遗留（不是本轮回归）

`theme_t8` 是**第五轮**（旧实现，无 tmp/rename）失败保存留下的空目录，无 manifest 但被 list 计入，
所以本轮计数 5 = 4 个有效 + `theme_t8` 残留。建议 `list()` 顺便过滤「无 manifest 的目录」，或手工清一次。

### 三条读数

- 新 faultlog：**无**（最新仍 `...20261202212916747.log`，21:29）
- 进程：存活 `20020063 24181 00:10:12`
- 取消：`textinput_after_cancel=0`（保存弹窗即时关闭）


## 第二批视图点检（隐私 / TTS 缓存 / 内置浏览器，2026-12-03 01:01–01:20）

- 设备树 HEAD 实测 019589d（Lead 报 bf6881a，**不一致**，按实测记）；包已 install -r，未 uninstall
- 目标 127.0.0.1:5555；装机后无新 faultlog

### A 隐私设置 —— 不可验：页面是占位，不是 PrivateConfigScreen

页面 dump（「隐私」顶栏下）：该页尚未移植 / 上游实现：ui/config/privateConfig/PrivateConfigScreen.kt / 状态见 PORTING.md。

根因（接线缺失，10b 类）：

1. PrivateConfigScreen.ets（213 行，9 项功能点在注释里齐全）与 PrivateConfigRouteScreen.ets（34 行，声称挂到 ConfigRoutes.PRIVATE）都在；
2. grep -c PrivateConfig entry/src/main/ets/ui/config/ConfigHost.ets = **0**；PrivateConfigRouteScreen 只被自己引用（引用文件数 1）；
3. ConfigHost.ets 的 route 分派链里没有 ConfigRoutes.PRIVATE 分支 → 落到末尾「其余入口：按目录表落到『尚未移植』占位页」（L170）。

因此 9 项（总开关 / 三个验证开关 / 验证保持时长 / 后台宽限 / 立即锁定 / 本地密码 / 生物识别）一项也无法点检。
键名已在代码里备好（当前 legado_settings 里这些键都不存在，与「从未写入」一致）：
private_enabled、private_verify_on_enter_group、private_verify_on_open_book、private_verify_on_app_start、
private_unlock_scope、private_background_grace_seconds。

### B TTS 缓存（音色池顶栏 → TTS 缓存）

1. 能打开、两页签存在：TabBar 下「缓存文件」（314,434）/「日志」（942,434），Tabs + TabContent 均渲染；
2. 「音频缓存保留时长」是 Slider（不是 dropdown）：拖动后屏幕读数 18，落盘 legado_settings：
   audioCacheCleanTime = n:18（改前该键不存在，默认 10）→ 持久化成立；
3. 两页签的「不可用」文案都真的渲染（无假列表、无假日志行）：
   - 缓存文件：不可用：本端朗读走 HTTP 音频流（service/audio/HttpReadAloudService），没有分章落盘缓存……
   - 日志：不可用：端上没有 TTS 通道的日志缓冲（现有的 RssDebug / Debug 只覆盖 RSS 与书源解析），本页不伪造日志行。

### C 内置浏览器（ROUTE_WEB_VIEW）

本批无调用方；按要求未尝试进入、未改代码、未注入路由。启动后主界面正常，无崩溃。

### 三条读数

- 新 faultlog：**无**（最新 ...20261202212916747.log，21:29，早于本次装机 01:01）
- 进程：存活 20020063 11322 01:01:04
- ArkTS 运行时异常：hilog -x 过滤 TypeError|Unhandled|Error: 且限 io.legato → 0 行


## 隐私页接线复验（2026-12-03 01:22–01:36，树 sha d877fcc）

判据：**占位页消失、真实页可点、六键落盘** —— 全部成立。

### 1 占位特征消失

- 上一轮失败特征 "该页尚未移植" 在 dump 里命中数 **0**（node pick.mjs find 尚未移植 | grep -c → 0）
- 取而代之的真实控件（dump 原文，各 1 行）：
  - "启用隐私保护, 关掉即整体休眠：不验证、不脱敏、不放守卫；密码与标记全部保留"（Toggle）
  - "切到私密分组时验证, 进入私密分组前需要验证"（Toggle）
  - "打开私密书籍时验证, 打开被标记为私密的书前需要验证"（Toggle）
  - "启动应用后主动验证, 否则等到首次访问私密内容时才验证"（Toggle）
  - "验证通过后保持多久, 每次都需要 / 本次会话 / 直到退到后台, 本次会话, ⌄"（四选项下拉，含 3 个 Option 节点）
  - "后台宽限秒数, 离开前台后多久才要求重新验证；0 = 立即, 0, ⌄"（选「直到退到后台」后才出现，符合上游语义）
  - "立即锁定, 清掉本次已解锁的书与分组授权，下次进入私密内容重新验证, ›"
  - 凭据与能力：“设置本地密码与生物识别：不可用 —— 本端 PrivateAccessRepository 没有密码采集/校验接口，也未接入生物识别（userIAM）；因此这两项不摆无效开关。”
  - “已解锁状态：未解锁；点下方「立即锁定」可清掉当前解锁状态，下次进入私密内容重新验证。”

### 2 六键读数（改前全为「不存在」，`grep -cE 'key="private_' 基线=0`）

| 键 | 改前 | 改后 | 操作 |
|---|---|---|---|
| private_enabled | 不存在 | b:1 | 总开关点开 |
| private_verify_on_enter_group | 不存在（默认 true） | b:0 | 关掉 |
| private_verify_on_open_book | 不存在（默认 true） | b:0 | 关掉 |
| private_verify_on_app_start | 不存在（默认 false） | b:1 | 点开 |
| private_unlock_scope | 不存在 | s:UntilBackground | 选「直到退到后台」 |
| private_background_grace_seconds | 不存在（默认 0） | n:30 | 行内输入 30 + 「确定」 |

### 3 立即锁定

- 点击后屏幕出现 toast「已锁定」（screenshot `.tmp-work/device-check/lock.jpeg`，01:34:13）
- 页面「已解锁状态」文案前后都是「未解锁」（本轮本就没有解锁态），因此**可断言读数只有 toast**；
  解锁态被清空的更强证据需要先解锁一次私密内容，本轮无解锁路径，不编造。

### 4 本地密码 / 生物识别

- 页面上**没有**开关或输入框节点（dump 里该区块只有一段说明文字，无 Toggle / TextInput / Button），即「不可点」而不是「灰掉可点」
- 原因原文即上一节最后一条引文（PrivateAccessRepository 无密码采集/校验接口、未接入 userIAM）

### 读数

- 新 faultlog：**无**（最新仍 ...20261202212916747.log，21:29，早于 01:22 装机）
- 进程：存活 20020063 32310 01:22:16
- hilog 过滤 TypeError|Unhandled|Error: 且限 io.legato：**0 行**

### 操作坑（供后续点检复用）

后台宽限秒数是行内 Input + 「取消/确定」按钮，点输入框后输入法弹出会把按钮顶到别的位置，
必须「输入 → keyEvent Back 收键盘 → 重新 dump 取「确定」坐标再点」，否则会静默丢弃输入（本轮前 4 次都这样丢的）。


## 朗读 hub（MultiRoleRule）与视频播放路由点检（2026-12-03 01:55–02:05，树 sha 1158ed4）

### S1 朗读 hub

- 占位特征：`该页尚未移植` 命中 **0**；页面标题 "朗读设置"
- **hub 实际只有 3 个可点入口**（派单写 7 个，与代码/实机不符；源文件 `ui/book/readaloud/cast/MultiRoleRuleScreen.ets` 里 ClickableSettingItem 也是 3 条 + 2 个说明组）：
  - "角色声音池, 按引擎分组的音色；启用 = 进朗读候选，排除 = 用户主动排除"
  - "正则角色规则, 正文命中指定文字时换成别的音色念，或不念改放音效"
  - "TTS 缓存, 音频缓存保留时长（缓存文件列表不可用，见该页说明）"
- 逐条点进去的落地页（dump 标题）：
  - 角色声音池 → **音色池**（顶部还有 "TTS 缓存" 动作，正文含 "朗读行为" 组）
  - 正则角色规则 → **正则角色规则**（页内说明："正则角色：规则可管理，朗读侧切分未移植"）
  - TTS 缓存 → **TTS 缓存**（含 "清理策略" 组）
- 返回：三条返回后都回到 hub（dump 标题回到 "朗读设置"，"角色声音池" 行仍在 y=514）
- 不可用/需从别处进入的原文（hub 底部两组）：
  - "需从阅读页进入"："背景音乐池 / 变声与音效 / 角色列表：上游这三页按「书 + 章」取数据，设置上下文里没有书，本端不在这里放入口……"
  - "不可用项"："胶囊外观：不可用 —— 端上没有胶囊样式存储（CastCapsuleStyle 全仓 0 引用）……"；"朗读引擎与音色：不可用 —— 引擎注册表未移植……"

### S2 VideoPlayer / ROUTE_READ_VIDEO

- DB 事实：`select name,type,(type&4) from books` → `book|264|0`；264 = 256(local) + 8(text)，**video 位（4）为 0**，即**没有视频书**
- 按要求未改代码、未注入数据；无法造出 isVideo 书（本地导入只有 epub，书源为 0 条）
- 路由存在性（源码侧）：`MainScreen.ets:229-231` 构造 `VideoPlayerParam` 后 `navigateToRoute(ROUTE_READ_VIDEO, …)`；
  `MainNavGraph.ets:463` 有 `routeName === ROUTE_READ_VIDEO` 分支；`ui/book/video/VideoPlayerScreen.ets` 存在
- 倍速：没有播放器实例，**无法实测**（不编结论）

### 读数

- 新 faultlog：**无**（最新 ...20261202212916747.log，21:29，早于 01:55 装机）
- 进程：存活 20020063 4235 01:56:00
- hilog TypeError|Unhandled|Error: 且限 io.legato：**0 行**


## 三屏规则页点检（高亮标签 / 词典 / 替换编辑，2026-12-03 02:00–02:20，树 sha 1158ed4）

DB 路径：`/data/app/el2/100/database/io.legato.kazusa/entry/rdb/legado.db`（+`-wal`/`-shm` 三件套），本地 sqlite3 查。

### A 高亮标签规则（highlight_tag_rules，列：id,title,pattern,enabled,order —— 无 color 列）

| 项 | 前 | 后 |
|---|---|---|
| 编辑（正则） | `测试.*` | `测试.*改`（同次 [order] 0→1） |
| 启用位（行内 Toggle） | `enabled=1` | `enabled=0` |
| 删除 | 1 行 | 0 行（UI「共 1 条」→「共 0 条」） |

- 排序（order 列）**无 UI 可验**：页面自述「导入/导出与拖拽排序本端不可用（见文件头 7、8）」
- 该表**没有颜色列**，上一轮派单要的 name+color+regex 里 color 无处落盘

### B 词典规则（dictRules，列：name,urlRule,showRule,enabled,sortNumber）

- 入口：我的 → 字典规则；dump 标题「词典规则」，`该页尚未移植` 命中 **0**
- 初始列表 **0 行**（DB 也是 0），页面写「在线导入不可用（assets/dictRules.json 未随包）；可用右上「新建」手动加一条」
  → 派单说的「上游 DictRule 默认数据在 DB 里」**不成立**：默认 json 没随包
- 新增：0 → 1 行，`测试词典|https://example.com/d?w=%s|.dict|1|0`
- **编辑不可执行**：行内只有 Toggle + 「删除」，源码 `ui/dict/rule/DictRuleScreen.ets` 虽有 bindSheet 编辑面板，但没有任何触发点（行 Row 无 onClick 打开 showEditor）
- 删除：1 → 0 行，页面回到「还没有词典规则」

### C 替换规则编辑（replace_rules）

- 入口：我的 → 替换净化；dump 标题「替换净化」，`该页尚未移植` 命中 **0**；初始 0 行（页面「还没有替换规则，点右上角新增」）
- 先新增一条（正常 UI 操作，非注入）：`id=1,name=测试替换,pattern=测试内容,replacement=替换后,is_enabled=1,is_regex=1`
- 再编辑 2 项：`name 测试替换 → 测试替换2`、`pattern 测试内容 → 测试内容2`（DB 前后值已核对）
- 保存后**回到列表**，列表显示 `测试替换2` / `测试内容2` ✅
- 作用域开关：源码有 `scopeTitle/scopeContent` 状态，但编辑页 dump 里没有「作用于标题/正文」控件，未抽样（按派单只抽样 2 项）

### 读数

- 新 faultlog：**无**（最新 ...20261202212916747.log，21:29，早于 01:57 装机）
- 进程：存活 20020063 6082 01:57:48
- hilog TypeError|Unhandled|Error: 且限 io.legato：**0 行**


## 词典规则编辑入口复验（2026-12-03 02:18–02:30，树 sha b577fa2）

前置：上轮删空后 `dictRules` 0 行，先用「新建」建 `测试词典|https://example.com/d?w=%s|.dict|1|0`，得到 1 行。

| 步骤 | 操作 | 读数 |
|---|---|---|
| 1 点标题开面板 | 点 (502,752) 规则标题 | 弹出「编辑词典规则」，三个输入框预填 `测试词典` / `https://example.com/d?w=%s` / `.dict` |
| 2 改 showRule | `.dict` + 追加 `2` | `rows=1`；`测试词典\|https://example.com/d?w=%s\|.dict2\|1\|1`（name/urlRule/enabled 未变，**sortNumber 0→1**） |
| 3 改名 | `测试词典` + 追加 `2` | `rows=1`，`old=0`，`new=1`；整行 `测试词典2\|https://example.com/d?w=%s\|.dict2\|1\|1` |
| 4 新建不带残留 | 点顶栏「新建」 | 面板三个 TextInput 全为 `""` |

结论：编辑入口已生效，按 name 主键 update（不新增行），改 showRule/改名都只影响 1 行。

### 读数

- 新 faultlog：**无**（最新 ...20261202212916747.log，21:29，早于 02:18 装机）
- 进程：存活 20020063 28074 02:18:41
- hilog TypeError|Unhandled|Error: 且限 io.legato：**0 行**


## dictRules sortNumber 保真复验 + 听书路由（2026-12-03 02:28–02:40，树 sha a89c80d）

### A sortNumber

前置：原有 1 行 `测试词典2|1`；用「新建」补到 2 行 → 新行 `测试词典B` 的 sortNumber = **0**（A4 事实）。

| 步骤 | SQL 结果 |
|---|---|
| 1/2 改第 1 行 showRule `.dictB → .dictBX` | `测试词典B\|.dictBX\|0` / `测试词典2\|.dict2\|1` → **sortNumber 未变、行序未变** ✅ |
| 3 改名 `测试词典B → 测试词典B2` | `old=0` `new=1`；`测试词典B2\|.dictB\|0` / `测试词典2\|.dict2\|1` → 主键更新、sortNumber 与行序不变 ✅ |
| 4 新建行 sortNumber | = **0**（上游实体默认，不是列表长度）✅ |

**新缺陷（这轮新发现）**：步骤 3 改名时，`showRule` 从 `.dictBX` **回写成旧值 `.dictB`**。
表现是「保存后列表刷新了 name，但编辑面板用的是列表缓存里的旧 showRule，未改动字段被旧值覆盖」——
与上一轮 sortNumber 0→1 同类（写回非当前 DB 值），只是这次被覆盖的是 showRule。需实现方查编辑面板的数据来源。

### B 听书播放页

- DB：`select name,type,(type&32) from books` → `book|264|0`；264 = local(256) + text(8)，**audio 位（32）为 0 → 没有 audio 书**
- 分派事实（源码）：`MainScreen.ets:255` `if ((bookType & BookType.audio) !== 0)` → `:257` 构造 `AudioPlayParam` → `openAudioPlay`（`:229`）→ `navigateToRoute(ROUTE_READ_ALOUD)`；
  `MainNavGraph.ets:381` 有 `routeName === ROUTE_READ_ALOUD` 分支、`:838` 解码参数。**注意路由名是 `ROUTE_READ_ALOUD`，不是派单写的 `ROUTE_AUDIO_PLAY`**
- 未造 audio 书（本地只有 epub、书源 0 条），按要求不改代码/不注入数据
- 朗读链未坏：设置 → 朗读（hub 标题「朗读设置」，副标题「朗读设置（上游 7 项）」）→ 角色声音池 → **音色池**页正常（含「朗读行为」组与「朗读引擎选择不可用：端上没有引擎注册表…」说明）

### 读数

- 新 faultlog：**无**（最新 ...20261202212916747.log，21:29）
- 进程：存活 20020063 11358 02:32:15
- hilog TypeError|Unhandled|Error: 且限 io.legato：**0 行**


## 词典规则回写缺陷复验 + 默认数据迁移（2026-12-03 02:33–02:42，树 sha 7a9b615）

### A 改名回写旧字段 —— 缺陷未修，复现

基线行（`order by sortNumber,name`）：汉典(0)、测试词典B2(0)、测试词典2(1)、海词英文(1)。

| 步骤 | 操作 | `select name,showRule,enabled,sortNumber` |
|---|---|---|
| A1 | 只改 `showRule` → **V = `.dictBV`** | `测试词典B2\|.dictBV\|1\|0` ✅ V 已落库 |
| A2 | 只改 `name`（测试词典B2 → 测试词典B23） | `测试词典B23\|.dictB\|1\|0` ❌ **showRule 回滚为 `.dictB`（A1 之前的值），V 丢失** |
| A3 | 只切 `enabled`（开关） | `测试词典B23\|.dictB\|0\|0` → enabled 1→0 ✅，showRule 保持当时值（不二次破坏），但 V 已在 A2 丢失 |

结论：**A2 复现上一轮的缺陷**——改名保存时把未改动的 `showRule` 写回 A1 之前的旧值（列表缓存里的 stale 字段覆盖 DB 当前值）。
行数不变（仍 4 行）、`sortNumber` 不变（0）、行序不变。

### B 词典默认数据迁移

- B1 基线：`count(*)` = **4**，行 = 汉典(0)、测试词典B2(0)、测试词典2(1)、海词英文(1)
- B2/B3：本次装机**第一次启动时迁移已执行**（我的基线在装机后取得），所以观察到的结果正是迁移后形态：
  `汉典|0`、`海词英文|1` 都在；我此前的测试行（测试词典B2 / 测试词典2）仍在；`百度汉语` count = **0**（已按规格删除）；
  总行数 4 = 原测试行 2 + 迁移新增 2 ✅
- B4 再冷启动一次（force-stop + start）：`count(*)` 仍 = **4**，未增加 → **幂等** ✅
- B5 版本标记：`preferences/legado_settings` 里 `<int key="needUpDictRule" value="3"/>`（grep 输出 `key="needUpDictRule">n:3`）

### 读数

- 新 faultlog：**无**（最新 ...20261202212916747.log，21:29）
- 进程：存活 20020063 15664 02:36:13
- hilog TypeError|Unhandled|Error: 且限 io.legato：**0 行**


## 多角色识别屏点检（2026-12-03 02:55–03:05，树 sha 480f0b0）

入口：我的 → 设置 → 朗读设置（hub）→ 多角色识别。

| 步骤 | 读数 |
|---|---|
| 1 进得去 | dump 标题「多角色识别」，`该页尚未移植` 命中 **0** |
| 2 四个输入位 | `开始标记 "<<"` / `结束标记 ">>"` / `池开始 "（"` / `池结束 "）"`，预览初始 `<<张三（男青年）>>` |
| 3 改开始标记 | 改为 `[[` 保存 → `cast_prefs`：`castMarkStart=[[`、`castMarkEnd=&gt;&gt;`、`castPoolStart=（`、`castPoolEnd=）`，其余三键不变 |
| 4a 清空 | 提示行 + toast 均为 **「符号不能为空」**；`cast_prefs` 四键不变 |
| 4b 5 个字符 | 输入 `abcde` 只留下 **`abcd`**（maxLength=4，第 5 个被吃掉，符合上游「最多 4」） |
| 4c 重复符号 | **未能构造**：向「池开始」`uitest uiInput text >>` 不生效（字段保持空），无法造出与结束标记相同的状态 |
| 5 恢复默认 | **点击两次（1325,2153 / 1325,2072）均无效果**，四个输入框未回默认值，`cast_prefs` 仍为 `[[ >> （ ）` |
| 6 预览 | 随输入实时变化：`[[]]张三（男青年）>>`、`abcd张三（男青年）>>` |

### 本屏新发现（待实现方确认）

1. 提示条残留：值已改（abcd）或已保存后，下面仍显示上一次的「符号不能为空」/「已保存，下一章生效」，不随输入清除。
2. 「保存」toast 与落盘不一致：点保存弹「已保存，下一章生效」，但 `cast_prefs` 的 mtime 停在 03:00:03、四键未变（当次编辑的值未写入）。
3. 「恢复默认」按钮点击无任何反应（输入框与 `cast_prefs` 都不变）。

### 词典改名复验（B）状态

- 本轮（480f0b0）**未取得新读数**：进入词典页后多次点击命中的是搜索框/标题而不是目标行（sheet 打开时列表坐标偏移），保存点击未生效。
- 上一轮（7a9b615）的复现读数仍在案：`测试词典B2|.dictBV|1|0` → 只改名后 `测试词典B23|.dictB|1|0`（showRule 回滚为旧值）。
- 该缺陷状态：**未修复（按 7a9b615 复现，480f0b0 未复验）**。

### 读数

- 新 faultlog：**无**（最新 ...20261202212916747.log，21:29）
- 进程：存活 20020063 4478 02:55:07
- hilog TypeError|Unhandled|Error: 且限 io.legato：**0 行**


## 多角色识别屏复验（按组件 id 定位，2026-12-03 03:09–03:15，树 sha 68cc0f5）

定位方式：`uitest dumpLayout` → JSON 里按 `id` 找节点 → 点 `bounds` 中心。可定位 id：
`castMarkStart [56,873][1200,1013]`、`castMarkEnd [56,1110][1200,1250]`、`castPoolStart [56,1347][1200,1487]`、
`castPoolEnd [56,1584][1200,1724]`、`castSave [56,2466][607,2606]`、`castReset [649,2466][1200,2606]`（底栏固定）。

| 步骤 | 读数 |
|---|---|
| 1 进屏/恢复默认 | 点 castReset → 预览 `<<张三（男青年）>>`；`cast_prefs` 四键 `&lt;&lt;` `&gt;&gt;` `（` `）` |
| 2 池开始填 abc | TextInput `text="abc"` → 点 castSave → `castPoolStart=abc`，mtime 03:12:24，其余三键不变 ✅（**首次点保存无效：键盘遮挡底栏，必须先 `keyEvent Back` 收键盘再点**） |
| 3 恢复默认 | 点 castReset → `cast_prefs` 四键回默认（mtime 03:12:47）、预览回 `<<张三（男青年）>>` ✅；**但输入框显示仍是旧值 `[[` / `abc`**（未刷新） |
| 4 提示条 | 清空开始标记 → 保存 → 提示 `符号不能为空`（`[0,2310][1256,2407]`），`cast_prefs` 不变 ✅；随后向该框输入 `x` → 同一 dump 里该提示节点 **TOTAL 0**（立即消失）✅ |
| 5 假成功 | 只把开始标记改为 `x` → 保存 → `castMarkStart=x`、mtime 03:14:05、其余三键不变；无「保存未生效」文案 ✅（上一轮的「toast 说已保存但没落盘」未复现） |

### 预览实时性（同一节点 `[56,1821][1200,1962]`）

- 恢复默认后：`<<张三（男青年）>>`
- 开始标记输入 `x` 后：`x张三（男青年）>>`（同节点、同 bounds，文本即时变化）✅

### 仍存在的缺陷

1. **恢复默认不刷新输入框**：`cast_prefs` 与预览都回默认，`castMarkStart`/`castPoolStart` 的 TextInput 文本仍显示重置前的 `[[` / `abc`
   （d1/d2/e1 三次 dump 一致；按 id 读到 `text="[["`、`text="abc"`）。后果是用户以为值没改回去。
2. 输入框为受控/非受控混用导致显示值滞后于状态（同一现象的另一面）：保存时写盘的是状态（`（`），显示却是 `abc`。

### 词典改名

- 本轮未做（Lead 已声明 `cases/dict-rule-edit` 覆盖该缺陷，不再追第三次）。

### 读数

- 新 faultlog：**无**（最新 ...20261202212916747.log，21:29）
- 进程：存活 20020063 19396 03:08:33
- hilog TypeError|Unhandled|Error: 且限 io.legato：**0 行**

## 复算命令

```bash
export T=127.0.0.1:5555
# A1 复现
hdc -t $T shell "ls -lR /data/app/el2/100/base/io.legato.kazusa/haps/entry/files/saved_themes"
hdc -t $T shell "ls -t /data/log/faultlog/faultlogger | head -3"
# 库读数
hdc -t $T file recv /data/app/el2/100/database/io.legato.kazusa/entry/rdb/legado.db /tmp/legado.db
sqlite3 /tmp/legado.db "select count(*) from books; select count(*) from chapters; select count(*) from book_sources;"
```
