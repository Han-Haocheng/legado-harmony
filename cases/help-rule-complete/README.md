# help-rule-complete（上游 `help/RuleComplete.kt` → 本端 `entry/src/main/ets/help/RuleComplete.ets`）

书源规则补全 `RuleComplete.autoComplete` 的 1:1 转写与 JVM golden 对拍。

## 上游与闭包

- pin：`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（`app/src/main/java/io/legado/app/help/RuleComplete.kt`，89 行）
- 闭包：`refs/b2/help-rule-complete/closure-min`，**1 文件 88 行**，`stubs=0 unresolved=0`（只用 kotlin-stdlib 正则）
- harness：`harness/Main.kt`（19 个输入，只调上游代码，期望值不在 harness 里）

## 判据

| 项 | 读数 |
|---|---|
| golden | `scenarios=1`，`items=19` |
| fidelity | `totalItems=19 sameItems=19 fidelityPct=100 missingScenarios=0 verdict=PASS` |

golden 生成命令：`apk2hap gen-golden --lang jvm --src refs/b2/help-rule-complete/closure-min --main refs/b2/help-rule-complete/closure-min/Main.kt --out out/case/help-rule-complete/golden --json`
（两次编译产物字节一致，`stable:true`）

## 覆盖内容（19 项）

- 入参边界：`null` 返回 `null`、空串原样返回（c01/c02）
- 不补全面：`@js:`、`{{}}`、`^##`、`preRule` 命中 `notComplete`（c06/c07/c08/c15/c16）
- 尾部规则：`##tail`、`##tail##more`（Kotlin `split(regex, 2)` 的第二段是**全部剩余**，不能截断）、`,{"a":1}`（c04/c05/c18）
- 类型分支：type=1 文字 / 2 链接 / 3 图片 / 其它原样（c09–c11/c17/c19）
- 图片修正：`img@text` → `img@alt`、`@css:img@text` 原样、XPath `//img.../@text` → `/@alt`（c12–c14）

## 替换即删除

- 删除：`entry/src/main/ets/service/source/BookSourceUtils.ets:476-544`（`NEED_COMPLETE`/`NOT_COMPLETE`/`FIX_IMG_INFO`/`IS_XPATH`/`splitTailIndex`/`autoComplete`/`replaceNeedComplete` 内联副本，69 行）
- 改接线：`entry/src/main/ets/ui/book/source/edit/BookSourceEditModel.ets` 的 import 与 6 处调用改到 `help/RuleComplete`

## 证据边界（未覆盖）

- ArkTS 正则与 JVM 正则的**引擎差异**只由本 case 的 19 个输入抽样证明，不证明全部输入等价；
  命名分组替换 `$<seq>` 与 Kotlin 的 `${seq}` 在这种输入下一致，未穷举。
- 产品侧消费者（书源编辑页）只改接线，不属本 case 的 golden 覆盖面。

## 复现

```
node cases/help-rule-complete/prepare.mjs --refs refs
apk2hap gen-golden --lang jvm --src refs/b2/help-rule-complete/closure-min --main refs/b2/help-rule-complete/closure-min/Main.kt --out out/case/help-rule-complete/golden --json
node cases/_shared/runner.mjs --case help-rule-complete --golden > out/case/help-rule-complete/actual.json
apk2hap verify-fidelity --golden cases/help-rule-complete/golden.json --actual out/case/help-rule-complete/actual.json --json
```

## 固定产物 sha256

| 文件 | sha256 |
|---|---|
| `entry/src/main/ets/help/RuleComplete.ets` | `01256bb14899fac0794300f354e5013a2a84af9ad5077de594f04f0dd09de222` |
| `cases/help-rule-complete/golden.json` | `3f8c59fa58250db76f8aa9fca6d404f47991dc35421fbaa4925cda25b03de62f` |
| `cases/help-rule-complete/harness/Main.kt` | `9cfd7752b845f63f656dc8120df44a6f3650d63b0b7726188370d3f477e417b8` |
