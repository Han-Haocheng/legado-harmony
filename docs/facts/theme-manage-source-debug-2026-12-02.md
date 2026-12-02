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
