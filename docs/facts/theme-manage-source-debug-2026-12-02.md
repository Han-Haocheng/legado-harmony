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
