# color-scheme-presets —— M3 主题预设色板（数据面 1:1）

被测物：`entry/src/main/ets/ui/theme/ColorSchemeData.ets`（生成物，勿手改）
生成器：`scripts/gen-color-scheme.mjs`
golden：`cases/color-scheme-presets/upstream.json`（同生成器从上游抽出）

## 规模
12 套预设 × 47 个 ColorScheme 构造参数 × 2（light/dark）= **1128 值**。
上游：`app/src/main/java/io/legado/app/ui/theme/colorScheme/*.kt`（12 文件 / 1297 行），
pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`。

## 复跑
```bash
node cases/color-scheme-presets/run.mjs --json     # g1 上游重抽 / g2 数据文件形状 / g3 逐值保真
node scripts/gen-color-scheme.mjs --check          # 数据文件与上游是否一致
```
判据：`pass=true` 且 `g3.totalItems=1128`、`g3.missing=0`。

## 范围
只覆盖**预设数据**；`AppThemeMode → 预设`的选表、47 角色 → 组件取色的分发属引擎层，另卡。
`PaletteStyle`（materialkolor 算法）与 Dynamic/Custom 模式不在此切片内。
