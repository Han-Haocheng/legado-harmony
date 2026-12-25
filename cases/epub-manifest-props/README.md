# case: epub-manifest-props（modules/book epub 解析核心批次 1 · 切片 c4）

> **证据边界（先读这条）**：golden 由**库内上游真实** Java 源码（3 文件闭包 + harness）经 `javac` 直接编译执行，
> 没有任何内存 stub 参与（stubFiles=0，manualExtractions=0）。但即便如此，golden 仍然只是「**这批 Java 源在 JDK 27 上的等价物**」，
> **不等于与原 Android 实现等价**（枚举 name()/ordinal 语义在 ART 与 JDK 间无已知分叉，但未做第二 JVM 交叉验证）。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `modules/book/src/main/java/me/ag2s/epublib/domain/ManifestProperties.java`（6 行接口）+ `ManifestItemProperties.java`（22 行枚举）+ `ManifestItemRefProperties.java`（17 行枚举），UPSTREAM.lock pin `2e2c63c3` |
| 闭包 | 3 文件 / 48 行（prepare 实测 totalLines=48；stubFiles=0） |
| harness | 4 场景 / 18 项（常量表声明序、valueOf 正查 + 非法值、接口多态 + ordinal） |
| 判层 | 控制层·模型（model 实体面）；1:1 逐字（类名/常量名/name 值逐字对齐） |

## 覆盖面

- `ManifestItemProperties`：7 个 EPUB3 item properties（cover-image/mathml/nav/remote-resources/scripted/svg/switch）常量表声明序 + getName。
- `ManifestItemRefProperties`：page-spread-left / page-spread-right 两常量 + getName。
- `ManifestProperties` 接口多态（枚举实例经接口引用取 name）+ ordinal 声明序。
- `valueOf` 正查与非法值 IllegalArgumentException（消息不入 golden，只取异常简单类名）。

## 证据缺口（未纳入 golden）

| 缺口 | 原因 |
|---|---|
| `valueOf` 的异常消息全文 | Java 消息含类名前缀，TS 侧 message 只写 "No enum constant X"；golden 只断言异常简单类名 |
| `getClass().getSimpleName()` 反射面 | TS 侧用常量表替代（replay 里 classNames 数组），不验证反射本身 |

## 九阶段读数（2026-12-26 实测，cwd=仓根，apk2hap-cli 0.2.1）

| 阶段 | 读数 |
|---|---|
| 1 判栈 | 复用批 A 结论（同一上游树 stackGate pass=true、route=source-translate）；本切片无新增 blockers |
| 2 闭包 | prepare 实测 files=3 / totalLines=48 / stubsInClosure=false |
| 3 分诊 | triage-boundary 无候选（.kt 漏斗不收 Java，#130 教训）；入口按 modules/book 覆盖缺口清单取（本切片是 78 文件域尚未有 case 的 59 文件中的 3 个） |
| 4 边界 stub | stubFiles=0、manualExtractions=0（javac 0 未解析） |
| 5 harness | 4 场景，无时间戳/随机/绝对路径 |
| 6 golden | exit 0、stable=true、runs=2（javac 394ms） |
| 7 转写 | `src/epubManifestProps.ts`（类名/常量名/name 值逐字；ordinal 用 static 块按声明序赋值） |
| 8 重放 | 4 场景 JSON 数组 |
| 9 保真 | verdict=PASS、fidelityPct=100、sameItems=18/18、missingScenarios=0 |
| 10 适配 | adapt-arkts --fail-on-residual：扫描 1 文件、残留 0 处、rc=0 |

## 与本端实现的关系（替换即删除）

证据基座批：`entry/src/main/ets` 当前无 ManifestProperties 对应物（Epublib.ets 无此类段），本切片只建立证据，不做产品接线；
接线由后续接线批统一做（本 PR 不碰 entry/）。

## 复现

```bash
mkdir -p .tmp-work/refs/epub-manifest-props
node cases/epub-manifest-props/prepare.mjs --refs .tmp-work/refs/epub-manifest-props
$HOME/.local/bin/apk2hap gen-golden --lang jvm --src .tmp-work/refs/epub-manifest-props/closure \
  --main .tmp-work/refs/epub-manifest-props/closure/Main.java --out out/case/epub-manifest-props/golden --json
cp out/case/epub-manifest-props/golden/golden.json cases/epub-manifest-props/golden.json
node --experimental-strip-types cases/epub-manifest-props/src/replay.ts > out/case/epub-manifest-props/actual.json
$HOME/.local/bin/apk2hap verify-fidelity --golden cases/epub-manifest-props/golden.json \
  --actual out/case/epub-manifest-props/actual.json --json
```

## 未验证项

- 产品构建 / reach 由 Lead 攒批（批次口径：批次内只做 golden/fidelity 自验）。
- ART 枚举语义与 JDK 27 的差异未做第二 JVM 交叉验证（本切片面内无已知分叉点）。
