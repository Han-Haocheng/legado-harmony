# case: epub-dom-util（modules/book 批次 2 切片 1 · DOMUtil 工具面）

> **证据边界（先读这条）**：本案 golden 由库内上游真实 `DOMUtil.java`（178 行）与 `StringUtil.java`（闭包 2 文件 / 485 行）经 javac 在 JDK 27 上直接执行，闭包内 stub 为 0、manual-extractions 为 0；它只证明这批 Java 源在 JDK 27 的语义，**不等于**与原 Android 实现等价（Android DOM 实现差异与字符集默认值不在证据面）。

## 范围与闭包

- 上游：`modules/book/src/main/java/me/ag2s/epublib/epub/DOMUtil.java` 与 `util/StringUtil.java`，UPSTREAM.lock pin `2e2c63c3a7d2`。
- 闭包：prepare 实测 files=2、totalLines=485；harness `Main.java` 落在闭包根，声明 `package me.ag2s.epublib.epub` 以访问包级类 DOMUtil。
- 3b 去污染：闭包无 tools/ 与 cases/ 路径。
- 3c 外部库可行性闸：只依赖 JDK 内建 `javax.xml.parsers` / `org.w3c.dom`，外部库符号 0 个；闸通过。
- 3d 自研耦合闸：manualExtractions=0、无 object 单例/Room/Koin；闸通过。

## 替身登记（第四档：平台替身）

| 替身 | 位置 | 可证范围 | 失效范围 |
|---|---|---|---|
| mini XML DOM 解析器 `src/xml.ts` | 仅 replay 侧，不在 store-only 与闭包内 | 命名空间感知解析（默认/前缀 xmlns）、属性 NS 查找、实体解码、CDATA 节点类型 4、cloneNode/setAttribute 语义，与 JDK DocumentBuilder 输出逐项对拍 | 只覆盖本案 XML 输入子集；DTD/外部实体校验、XML 1.1、复杂空白归一未实现 |

## 九阶段读数（2026-01-02 实测，apk2hap-cli 0.2.1）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用 modules/book 既有判栈结论，本切片无新增 blockers |
| 2 闭包 | prepare files=2 / totalLines=485 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选；入口按批次切片表取 DOMUtil + StringUtil |
| 4 边界 stub | stubFiles=0、manualExtractions=0；javac 0 未解析 |
| 5 harness | 7 场景（属性/文本子节点/查找值/NS 列表两重载/首元素/文本内容），JDK DOM 真解析 |
| 6 golden | exit 0、stable=true、runs=2 |
| 7 转写 | src/epubDomUtil.ts（DOMUtil 全 7 方法 + StringUtil 两方法）+ src/xml.ts（平台适配） |
| 8 重放 | 7 场景 / 41 项 |
| 9 保真 | verdict=PASS、fidelityPct=100（41/41 项、7/7 场景）、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual 残留 0（扫描 1 文件） |

## 覆盖面

- `DOMUtil.getAttribute`：NS 命中、NS 空时回落无命名空间属性、缺失返回空串。
- `getElementsTextChild`：后代 NS 命中（含嵌套同名元素）、直接文本子节点 trim、未命中返回空列表。
- `getFindAttributeValue`：name 忽略大小写命中、结果属性空白跳过、缺属性返回 null。
- `getElementsByTagNameNS`（Element/Document 两重载）：NS 优先、回退 tagName、均无返回 null。
- `getFirstElementByTagNameNS`：NS 首个、回退首个、无匹配 null。
- `getTextChildrenContent`：null 入参、直接文本拼接 trim、嵌套元素文本忽略、CDATA 忽略、中文与实体。

## 转写面（重要）

- **全转**：`DOMUtil` 7 个静态方法与 `StringUtil.isEmpty/isNotBlank/isBlank`（StringUtil 其余方法见 cases/epub-string-util）。
- **未转**：Java DOM 接口实现本身（由 replay 侧 mini parser 承载），ArkTS 产品侧 XML 能力另走系统解析器。

## 差异登记

- `String.trim()` 在 TS 用 `trim()` 近似 Java `<= U+0020` 截断；本案输入仅 ASCII 空白，行为一致。
- 包级类访问：Java 用同包 main 类，TS 侧 DOMUtil 直接 export。

## 与本端实现（替换即删除）的关系

证据基座切片：本 PR 不触碰 `entry/**`，产品接线与旧实现删除由后续接线批统一处理（删除：无）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-dom-util
node cases/epub-dom-util/prepare.mjs --refs .tmp-work/refs/epub-dom-util
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-dom-util/closure --main .tmp-work/refs/epub-dom-util/closure/Main.java --out out/case/epub-dom-util/golden --json
node --experimental-strip-types cases/epub-dom-util/src/replay.ts > out/case/epub-dom-util/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-dom-util/golden.json --actual out/case/epub-dom-util/actual.json --json
```

## 固定产物（sha256）

| 文件 | 行数 | sha256 |
|---|---|---|
| cases/epub-dom-util/golden.json | 1 | 018c91782ccd36b98097da18b4346c3e66e2246936664bc8a8c7f62d862e751f |
| cases/epub-dom-util/harness/Main.java | 218 | a7cc3f7cdd165971a35f3fee957cda274970ca06f20fd95af688e09cc02377a0 |
| cases/epub-dom-util/prepare.mjs | 50 | b594da4ea504deb0e847caf662aa879c5d96bcb7b2eb48fff93968f036ed3eb0 |
| cases/epub-dom-util/case.json | 116 | 097629d7e9f3eff717b23253fecf2d82a74bbe8d132a8a6edad26401aaca304b |
| cases/epub-dom-util/src/epubDomUtil.ts | 170 | 082fcc24c4cc6ee2216bb5334d28075f57239220cc036d22446ec56cb52188bc |
| cases/epub-dom-util/src/replay.ts | 145 | 6d5904f17e624285b5fae6c4db976c8b1b2febeca077d897df09fde54cbab4ee |
| cases/epub-dom-util/src/xml.ts | 643 | b44aa29d3ad26f38a136501fb363a885b37eab86a4923d85dd4d90d96358e254 |

## 未验证项

- 产品构建与 reachability-probe 由 Lead 攒批另排；本 PR 只做 golden/fidelity 自验。
- JDK 27 之外的 DOM 实现差异、非 UTF-8 默认字符集未取证。