# RSS 翻译门禁 fixture（model/rss + 实体 + ui/rss）

> 上游：`app/src/main/java/io/legado/app/model/rss/`（Rss.kt 160 + RssParserByRule.kt 131 + RssParserDefault.kt 149）
>       `data/entities/{RssSource,RssArticle,RssStar,RssReadRecord,BaseRssArticle}.kt`（约 440 行）
>       `help/source/RssSourceExtensions.kt`（57 行）
> 采用版：`harmony/entry/src/main/ets/model/rss/*.ets`（8 文件）、`data/entities/Rss*.ets`（5 文件）、`ui/rss/**`
> 原始证据：`.refs/rss-case/`（未入库；根 `.gitignore` 的 `.*/` 规则排除）

## 1. 门禁口径

20 个场景 / 342 页。覆盖两类解析器：

- **默认解析器**（`RssParserDefault` + 自写 XML 拉取器）：6 个真实 RSS/Atom 快照 —— BBC（media:thumbnail + CDATA）、
  少数派、Solidot（CDATA link/desc + CJK）、V2EX（Atom → 0 条）、阮一峰 Atom（→ 0 条）、合成边界 feed；
- **规则解析器**（`RssParserByRule` + `model/analyzeRule`）：少数派 XML（普通规则 / `@CSS:` 前缀）、
  HN 首页（`@href` / 下一页相对地址绝对化）、反向 `-`、`ruleNextPage=PAGE`、描述规则为空 → null、
  合成列表页（相对 link/image/next 绝对化、根相对地址）、列表级/单项级 `@put`（variable 列）、
  IT之家 JSON（全部规则 / image 空回落 baseUrl / 反向）、列表规则空白 → 回落默认解析器、空 body → NoStackTraceException。

每页形状：第 0 页 `count=N|nextUrl=..|error=..`，其余 `i=..|title=..|pubDate=..|desc=..|image=..|link=..|sort=..|origin=..|variable=..`。

## 2. 保真度（实测）

| 项 | 数值 |
|---|---|
| golden | 20 场景 / 342 页 / 152 KB，两次 kotlinc 运行逐字节一致 |
| ArkTS 文本重放 | **100%（342/342 页，20/20 场景）** |
| 重放副本生成 | `tools/make-parity.mjs`：10 个 .ets → .ts，仅 22 处 import 路径重写，0 行语义改动 |
| 规则引擎 | 复用 `model/analyzeRule`（重放时用 `.refs/source-l1a/ts` 的已验证实现，475/475 条记录） |
| ArkTS 可达编译（staged 副本） | **472 模块 / 0 error / 0 WARN / PASS**（`reachability-probe`，含 `entry/oh_modules` 的 `@legado/jsengine` HAR） |

## 3. 上游 bug 照抄（golden 钉住的）

1. `RssParserDefault` 的 `pubDate` 分支 `continue@loop` 不刷新 eventType：`<pubDate><tag>…</tag></pubDate>`
   的日期取不到（d06 第 2 条 pubDate=null）。
2. `getImageUrl` 只认双引号 `src="…"`。
3. 默认解析器不做标题判空（空标题 item 照样入库，d06 第 4 条）。
4. `ruleImage` 空串时 `getString(..., isUrl=true)` 回落 baseUrl，规则型源每条文章 image = 列表页地址（r01/r11）。
5. 规则单项标题为空丢弃；默认解析器不丢。

## 4. 目录内容

```
golden.json               # 20 场景基准（152 KB）
fixtures/                 # 真实 RSS/Atom/HTML/JSON 快照 + 合成边界 feed/列表页 + scenarios.json
replay.ts                 # 同形重放（node replay.ts fixtures actual.json）
parity/                   # 从 harmony 的 .ets 复制来的重放副本（import 路径已重写）
tools/make-parity.mjs     # 重新生成 parity/
tools/gen-golden.sh       # 重新生成 golden（需 kotlinc + jsoup/gson/commons/jsonpath + kxml2）
src/                      # Kotlin golden harness（上游 Rss* 文件 + 实体/替身 + Main.kt）
known-deviations.md       # 跨模块已知差异（engine/Utils.getAbsoluteURL 空相对地址）
```

## 5. 复跑

```bash
export ARKTS_PORT="$(git rev-parse --show-toplevel)/tools/arkts-port"
cd harmony/testdata/rss

# 重放（需要 .refs/source-l1a/ts 规则引擎参考实现；不在本目录，属未入库证据）
node replay.ts fixtures actual.json
node "$ARKTS_PORT/cli/verify-fidelity.ts" --golden golden.json --actual actual.json
```

重新生成 golden：

```bash
# 需要：.refs/source-l1a/src（Kotlin 参考实现）与 .refs/source-l1a/lib/*.jar，
#       以及 kxml2-2.3.0.jar（org.xmlpull.v1 实现）
bash tools/gen-golden.sh
```

## 6. 已知缺口

1. **XML + CSS 规则的 CDATA 取值未进 golden**：重放用 TS 参考引擎在 XML 模式下把 CDATA 当 `cdata` 节点，
   `@text` 取不到（少数派无 CDATA 正常）。参考引擎缺口，不在本模块代码；CDATA 路径由默认解析器覆盖。
2. **`getAbsoluteURL(base, '')` 跨模块差异**：见 `known-deviations.md`（已上报 Lead / 数据层）。
3. `Rss.ets` 编排层依赖 AnalyzeUrl/HttpFetcher，未进 golden；URL 构造由书源链路（`.refs/source-l1a`）覆盖。
4. UI（`ui/rss/**`）是 Compose→ArkUI 手工映射（RichText 取代 WebView），无 Node 重放，见各文件头边界说明。
