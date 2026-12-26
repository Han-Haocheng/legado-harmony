# readaloud-config-rows —— 朗读设置行（issue #405 波2-b）证据

被测物（产品真身，非转写）：

| 文件 | 角色 |
|---|---|
| `entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets` | 三 tab 行实现（常规 / 引擎与音色 / 角色与配乐），上游 `ui/book/read/sheet/ReadAloudConfigContent.kt`（pin `2e2c63c`，619 行） |
| `entry/src/main/ets/help/config/settings/ReadAloudSettings.ets` | 字段 ↔ `PreferKey` 表：`read()`（键 → 字段）与 `toPrefMap()`（字段 → 键） |
| `entry/src/main/ets/help/config/settings/SettingsGateways.ets` | 唯一保存通道 `readAloud.update`（行内 `save()` 的唯一出口） |

## 判据

```bash
node cases/readaloud-config-rows/verify.mjs --stage all --json   # s1 + s2
node cases/readaloud-config-rows/verify.mjs --stage s1            # 只跑行级判据
node cases/readaloud-config-rows/verify.mjs --stage s2            # 只跑字段 ↔ PreferKey
```

判据：退出码 0 且 `pass=true`、`fail=0`（条数现算，见 `--json` 的 `items`）。

## 复现

```bash
node cases/readaloud-config-rows/verify.mjs --stage all --json
```

## 固定产物（sha256，本次读数 2026-12-15）

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets` | `c34121641c9e9bc23ccea4be06dc2ede21ec510d8700358debdadf451b4a9633`（2026-12-16 迁 import 后重跑复算，见 PR #506） |
| `entry/src/main/ets/help/config/settings/ReadAloudSettings.ets` | `a49310405896e8ffcbb349016dc476008fb3789c08b0da80341d7e71620b6a36` |
| `cases/readaloud-config-rows/verify.mjs` | `eff12b73cd39a6b09df55edfdac709f2f6866c1653fa4bdc70403d1ca2a8b4e7` |

复算：`sha256sum <上列路径>`；任一条不一致说明被测物或语料已被改动，须重跑本 case 并核对期望值（`items=73`、`fail=0`、`unique=73`，条数现算）。

## 证据边界（不许夸大）

- **无 golden**：本卡是视图侧行补全，按 AGENTS.md §2/§4.1「视图不产 golden」处置。
- **s1 是源码级判据**：断言三 tab 标签与每行的「读形态 + 写形态」在产线文件里在场（含计数），**不证明** ArkUI 渲染、点击与滚动行为。
- **s2 解析产线源文件的两张映射表**：断言每行字段在 `read()` 与 `toPrefMap()` 两向都在场、两向键名一致、读写键集合互不漂移。它**不执行 ArkTS**（PIPELINE 硬性规则 8：Node 侧解析 ≠ ArkTS 运行时等价），**不覆盖** AppConfigStore 真实落库。
- **平台替身行只到「行 + 对齐读写」**：唤醒锁 / 媒体控制 / 播放器背景 / 悬浮窗权限 / 电池优化等行的行为消费者未建（归各归属卡），登记见 `docs/known-deviations.md`「朗读设置行（#405）」节。
- **设备项未验证**：装机后逐行读写、胶囊外观与三个跳转入口的实际落地效果未点检（归 device 角色）。
