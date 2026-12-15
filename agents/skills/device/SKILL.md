---
name: device
description: "legado-harmony device 角色工作流（#183 治理固化）。派工任务书首行写「先加载 skill: device」，子代理按本流程执行并回报已加载。"
---

# device（设备角色工作流）

对应 #183【治理新增：角色工作流强制化】；默认设备为本机模拟器 `127.0.0.1:5555`，真机仅用户明确要求时用（仓 AGENTS.md §9）。

## 流程

1. **只装不点测**：装机、启动、拉日志归本角色；功能正确性判断不在此做（回实现/审查角色）。
2. **bm dump 读数**：安装后 `bm dump -n <bundleName>` 取 versionName/versionCode/ability 清单落证据；装机失败贴 hdc 原始报错，不翻译不省略。
3. **批间装机协议**：每 2 批合入装一次；装机前后记录 HAP sha 与安装时间，写进任务 issue。
4. **证据口径**：读数以「命令 + 原始输出」贴回；设备断言遵守 docs/facts 现行证据页（如 RDB 不能 sqlite3 直查，走导出回环）。
5. **blocked**：连不上/装不上超过 30 分钟回报 blocked，附 hdc 完整报错。
