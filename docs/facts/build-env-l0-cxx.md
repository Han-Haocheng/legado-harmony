# l0 构建门禁：陈旧 `entry/.cxx` 导致的 E2BIG 与 CompileResource 假错

- 日期：2026-11-29
- 树 sha：`45ce03c3b`（`harmony/feat-m1`）
- 状态：**实测**（前后两次 `test-tier.sh l0` 对照）
- 口径：`bash scripts/test-tier.sh l0` = `hvigorw assembleHap --no-daemon`，判 PASS 需 `arktsErrors=0` + compile ok + package ok

## 症状

```
[l0] FAIL reason=compile=missing,package=missing,exit=255
> hvigor ERROR: Failed :entry:default@BuildNativeWithNinja...
> hvigor ERROR: 00303300 Configuration Error
> hvigor ERROR: Failed :entry:default@CompileResource...
> hvigor ERROR: 00305010 Syntax Error
```

两条错误细节（`.tmp-work/reports/l0.log`）：

1. `00303300 Configuration Error` — 执行 `ninja -C entry/.cxx/default/default/debug/arm64-v8a` 时
   `hvigor WARN: ninja: fatal: posix_spawn: Argument list too long`；同一条命令在 clean env
   （`env -i PATH=/usr/bin:/bin`）下复现，排除环境变量体量（`env | wc -c` = 1153 B，`ARG_MAX` = 2097152）。
2. `00305010 Syntax Error` — `Error Message: Cannot read properties of undefined (reading 'getName')`，
   前面伴随 `text_toolbar_select_all` 在 `cmp/ohpm/@cpf-kmp-cmp/compose` 与
   `entry/build/.../resource_str` 双声明的 warning。

## 根因

**首因是 1，2 是它的下游症状。**

- `entry/.cxx/.../build.ninja` 里最长的一行命令 **133 947 字节** > Linux `MAX_ARG_STRLEN` = **131 072**，
  `posix_spawn` 直接 E2BIG，ninja 在任何 edge 执行前就退出（`ninja -v` 连命令行都打不出来）。
- 该 `build.ninja` 生成于 `e9e33936d`（打开 `CMAKE_NINJA_FORCE_RESPONSE_FILE`）**之前**；flag 只影响重新 configure
  之后生成的规则，陈旧构建目录不会自我修复。
- `CompileResource` 的 `getName` 崩溃是同一批陈旧中间件（native configure 失败后的半成品 res 合并）连带产物：
  资源本体是干净的 —— 扫 `entry/src/main/resources` + `cmp/ohpm` 全部 `/element/`、`/profile/` JSON：
  `files=11 bad=0 dupFiles=0`（无名条目 0、同文件重名 0）。

## 处置与复算

```
rm -rf harmony/entry/.cxx
bash harmony/scripts/test-tier.sh l0
# [l0] PASS arktsErrors=0 compile=ok package=ok sign=SKIPPED-ENV
# [l0] OK   rc=0
```

重新 configure 后 `build.ninja` 走响应文件，长命令行不再进 argv，两个错误一起消失。

## 结论与用法

- 见到 `BuildNativeWithNinja` / `00303300` / `posix_spawn: Argument list too long`：**先删 `entry/.cxx` 重编**，
  不要按 `CompileResource` 的 `getName` 去改资源 JSON。
- `entry/.cxx` 是纯生成物（2.0 M），删除可自愈，不入库。
- 该失败与任何 `.ets` 业务改动无关；本页记录时的工作区改动只有 `harmony/build-profile.json5`（用户签名配置，常脏）。
