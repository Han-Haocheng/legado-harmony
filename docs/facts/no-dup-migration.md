# 替换即删除 · 迁移中清单与删除路线图

树 sha：`feat/cast-image-store @ 381c27f`（工作树 `.dsh-ops/worktrees/m1int`）｜日期：2026-12-03｜
状态：**实测**（数字全部由 `node scripts/check-no-dup.mjs --json` 现算）｜依据：`AGENTS.md` §5.1（规则只在那里写一份，本页不复述）。

## 1. 清单真源在哪

- **族表 / canonical / 上游依据 / 豁免判据**：`docs/facts/reuse-index.json`（唯一真源，查询用 `node scripts/find-reuse.mjs <能力>`）。
- **当前副本数（棘轮上限）**：`scripts/no-dup-baseline.json`（由 `--write-baseline` 生成，只许降）。
- 本页**不复制**上面两份数据；只登记「迁移中清单」的批次、顺序与前置条件——这是 §5.1 例外②要求的登记处。

## 2. 批次（每批 PR 只能让本页的批次变短，不许变长）

| 批次 | 内容 | 族（id 见 reuse-index） | 前置 / 判据 |
|---|---|---|---|
| 1 | Toast 收敛到唯一出口 `ui/common/AppToast.ets` | toast / toastDirect | 先建 AppToast，再改调用点，最后删私有包装；**同一 PR 内包装与调用点一起归零** |
| 2 | 颜色与体积格式化收敛到 `utils/Color.ets`、`utils/Format.ets` | formatSize / hexToArgb / argbToHex / withAlpha | 三个 HEX→ARGB 已行为分叉，合并前先定「以哪份为准」并补断言 |
| 3 | 路径与 file URI 收敛到 `utils/FileUtils.ets` | fileUrl / parentOf | `data/` 侧那份属上游 1:1（见 reuse-index 的 upstream），只删 `ui/` / `feature/` 侧 |
| 4 | 阅读设置仓储同名双类收敛 | readSettingsRepo | **先查 golden 钉的是哪一份再删**（见 §3） |
| 5 | 前端结构收敛到 `ui/common`（返回键 / 版式 / 同名 struct / 孤儿组件） | uiBackKey / uiHandcraftLayout / uiDupStruct / orphanUiFiles | 验收看**旧文件消失数**：新增组件必须同时退掉一个孤儿，否则门禁红 |
| 6 | case 入口收敛到 `cases/_shared/` | caseRunEntry / caseReplayEntry / caseAssertHelper / caseGoldenBlock | 只抽「读 golden + 比对 + 出 verdict」，**不抽期望值来源**（见豁免族） |
| 7 | 门禁脚本收敛到 `scripts/_*.mjs` | gateArgParse / gateExitCodes / gateApk2hapResolve / gateJsonEnvelope / gateHelpText / gateBaselineRatchet / gateAnsiStrip | 参数解析要带 `unknown` 策略开关（`ui-assert` 静默忽略、其余 exit 2） |
| `SettingsGroup` / `SettingsDivider` | `ui/common/settings/SettingsGroup.ets`（B2a 新建） | `ui/config/components/SettingItems.ets:126-180` | B2c 整文件删除 |
| `SettingRow`（行骨架） | `ui/common/settings/SettingRowBase.ets` | `SettingItems.ets:183-258` | B2c |
| `NavRow`（原 `ClickableSettingItem`） | `ui/common/settings/NavRow.ets` | `SettingItems.ets:260-279` | B2c |
| `InputRow`（原 `InputSettingItem`） | `ui/common/settings/InputRow.ets` | `SettingItems.ets:337-419` | B2c |
| `DropdownRow`（原 `DropdownSettingItem`） | `ui/common/settings/DropdownRow.ets` | `SettingItems.ets:485-574` | B2c |
| `SettingsHintText` / `SettingsPage` / `SettingsTheme` | `ui/common/{settings,theme}/` | `SettingItems.ets:576-589 / 595-652 / 56-125` | B2c |

## 3. ReadSettingsRepository：不许盲删

两份同名类各 ~97 个 setter（`data/ReadSettingsRepository.ets` 与 `data/repository/ReadSettingsRepository.ets`，
`di/AppModule.ets` 靠 import 别名共存）。删之前**必须**先确认 golden / fidelity 钉的是哪一份：

- 查哪些 case 引用了它：`grep -rln "ReadSettingsRepository" cases/ entry/src/main/ets/di/`
- 查 golden 里的字段来源：在命中的 case 里核对 `case.json` 的 `upstream.paths` 与 `README.md` 的「转写面」；
- 判据：golden 覆盖的那份留作 canonical，另一份删；**删完必须让该 case 仍 PASS**，否则说明钉的是被删的那份，回去改。

## 4. 豁免族（不该合，判据在 reuse-index 的 exempt 段）

`prepare.mjs` 样板、harness 改写表、golden 期望值来源、`ui-assert` 像素基线、`HERE` 自推、`docs/facts/*.md` 快照、
`fidelityPct` 字段——它们**不进棘轮**，查 `node scripts/find-reuse.mjs --exempt`。

- **B3 已完成**：`ui/widget/components/SettingItems.ets`（181 行，1 条 shim + 3 个重复 struct）已删除；画廊改用 kit 行，全仓不再有 `SettingItems` 文件（`ui/widget/components/TinySettingItems.ets`、`CompactSettingItems.ets` 是不同组件，保留）。

## 5. 基线怎么滚

1. 删完一批 → `node scripts/check-no-dup.mjs` 应显示该族「降」；
2. `node scripts/check-no-dup.mjs --write-baseline` 收紧（若某族比基线**变松**会拒绝写入，需 `--allow-increase` 显式放行）；
3. 收紧后本页把对应批次行删掉——**批次表只许变短**。