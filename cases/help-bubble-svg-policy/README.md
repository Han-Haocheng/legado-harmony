# help-bubble-svg-policy（上游 `help/config/BubbleSvgPolicy.kt` → 本端 `entry/src/main/ets/help/config/BubbleSvgPolicy.ets`）

气泡模板 SVG 的安全闸：禁 DOCTYPE/实体/外部样式表/脚本/foreignObject/事件处理器/外部引用，并抽取出包内资源引用。

## 上游与闭包

- pin：`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（`BubbleSvgPolicy.kt` 63 行）
- 闭包：`refs/b2/help-bubble-svg-policy/closure-min`，2 文件 235 行（含 `PackageResource.kt` 的 `PackageResourcePolicy`）
- 桩：只有 `androidx.annotation.Keep`（注解，无行为）

## 判据

| 项 | 读数 |
|---|---|
| golden | `scenarios=1 items=18`（`stable:true`） |
| fidelity | `verdict=PASS fidelityPct=100 totalItems=18 sameItems=18 missingScenarios=0` |
| case | `pass=true counts={pass:4,warn:0,fail:0,skip:0}` |

## 覆盖内容（18 项）

- `escapeText`：`& < > " '` 五类转义一次到位
- `validate`：非 SVG、`<!DOCTYPE`、`<!ENTITY`、`<?xml-stylesheet`、`<script`、`<foreignObject`、`onload=` 事件、`href="https://…"` 外部引用、`url(https://…)` 外部 URL
- `validate` 放行：`#anchor`、`data:image/…`、`assets/a.png`、`url(assets/x.png)`、`url('assets/y.png')`
- `packageReferences`：从 `href`/`xlink:href`/`url()` 三处提取、排序去重；空 SVG 返回 0

## C 类（平台替身）说明

- `java.util.Locale.ROOT.lowercase` → `toLowerCase()`；Kotlin 的 `RegexOption.IGNORE_CASE/DOT_MATCHES_ALL` → JS flags `i`/`s`。
  可证范围：18 项输入下的匹配结果完全一致。失效范围：Unicode 大小写折叠的特例（如土耳其语 i）未验证。
- 正则的 `lastIndex` 需要手动重置（`g` 标志有状态）；产品里两处循环前都显式置 0。等价性由「连续调用两次仍一致」隐式覆盖（p1/p2 相邻调用）。
- `PackageResourcePolicy.isSafeReference` 的符号链接语义同 `help-package-resource` 的 C 类说明（未实现 realpath）。

## 证据边界（未覆盖）

- 真实 SVG 解析/渲染不参与（只做字符串与正则判定，与上游一致）。
- 超长 SVG、嵌套 `<style>` 内的多段 `url()` 只覆盖单段。

## 替换即删除

- 新移植文件，本端此前无同名实现；无删除项。

## 复现

```
node cases/help-bubble-svg-policy/prepare.mjs --refs refs
apk2hap gen-golden --lang jvm --src refs/b2/help-bubble-svg-policy/closure-min --main refs/b2/help-bubble-svg-policy/closure-min/Main.kt --manual-extractions cases/help-package-resource/manual-extractions.json --out out/case/help-bubble-svg-policy/golden --json
node cases/_shared/runner.mjs --case help-bubble-svg-policy --golden > out/case/help-bubble-svg-policy/actual.json
apk2hap verify-fidelity --golden cases/help-bubble-svg-policy/golden.json --actual out/case/help-bubble-svg-policy/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/config/BubbleSvgPolicy.ets` | `72d6d7438f6fbfc7b1c977a31f03009c79430a9a47225ee0fa2f265c2f73b8d8` |
| `cases/help-bubble-svg-policy/golden.json` | `92efa831669cf9e410c0f7bef25155db19d73e362b482793b6481523deee4d96` |
| `cases/help-bubble-svg-policy/harness/Main.kt` | `dd767ebdbacdd6d5d4c174ea0673218d1ce048ceefe2ad65eb37776660371452` |
