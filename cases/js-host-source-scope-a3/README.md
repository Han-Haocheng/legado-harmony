# cases/js-host-source-scope-a3 —— L3 source-scope golden（A2-A3）

Goal: #183（书源 JS → A2-A3：BaseSource.evalJS 绑定组装 + SharedJsScope 共享 scope + exploreKinds 缓存键 + infoMap 绑定）。

## 1. 被测对象与边界

- 实现：`service/jsengine/SourceScopeBindings.ets`（纯函数：bindingsJson 组装 / exploreKindsKey /
  sourceScopeKey / extractExploreJsStr / isJsonObjectText，零依赖可重放）+
  `service/jsengine/SourceScopeEvaluator.ets`（设备面：evalSync 到常驻 runtime 全局承载共享 scope、
  jsLib JSON 逐值导入去重）+ 接线：BookSource.exploreKinds JS 分支（缓存→eval→ERROR kinds 兜底→
  JSON/文本双解析）+ clearExploreKindsCache + AnalyzeUrl.evalJS（key/page/result 绑定）。
- ACache 面：上游 ACache("explore")/ACache(shareJs) 由 F1 CacheManager 文件段承载（putFile/getFile/delete），
  不另建第二实现（reuse-index jsHostCache 族）。
- js-host-source-scope-a3 判据：verify-fidelity PASS / fidelityPct=100 / totalItems=10（10 向量）；阳性对照篡改即 FAIL。

## 2. golden 向量 → 上游出处（人工推导，非 kotlinc 执行产物）

| 向量 | 上游依据（@ 2e2c63c） |
|---|---|
| s1 bindings 键形/内容 | BaseSource.kt L333-343（baseUrl 标量 + infoMap 对象；java/cookie/cache=prelude 全局） |
| s2 extra 合并 | BaseSource.kt bindingsConfig（configureScriptBindings result/book/chapter） |
| s3 exploreKindsKey 稳定性 | BookSourceExtensions.kt L52-54 md5(bookSourceUrl+exploreUrl) |
| s4 sourceScopeKey null/8hex | SharedJsScope.kt L39-41 |
| s5 jsStr 提取 | BookSourceExtensions.kt L74-79 |
| s6 isJsonObjectText | SharedJsScope.kt L46 |
| s7 共享 scope 持久 + bindings 读取 | SharedJsScope getShareScope（prototype 复用）+ BaseSource.evalJS |

## 3. 本批缺口（1:1 缺口语明，失效范围写清）

1. **per-jsLib scope 隔离**：上游 SharedJsScope 每 jsLib 独立 scope + preventExtensions；本端 = 常驻
   runtime 全局共享（跨 jsLib 全局变量互相可见）。失效范围：不同 jsLib 源的全局名冲突会互相覆盖。
2. **键函数 FNV-1a vs 上游 md5**：内部索引等价（不外泄给规则）；磁盘缓存键值与上游 md5 不通用。
3. **infoMap 方法面**：上游 InfoMap(sourceUrl): MutableMap（规则用 infoMap.put/get）；本端 JSON 对象
   注入（属性语法可用，put/get 不在）。
4. **jsLib URL 值下载**：上游 SharedJsScope 下载 URL js 并 ACache(shareJs) 缓存；本端跳过 URL 值
  （网络依赖），纯文本/JSON 形态已覆盖。
5. **bindings source/book 实体引用**：上游注入实体对象；本端 null（E 类 getSource 接线批次补）。
6. **AnalyzeUrl bindings 的 speakText 等 TTS 字段**：本端实例未携带 → 缺省 null。

## 4. 为什么不是 kotlinc golden

上游 evalJS/SharedJsScope 依赖 Rhino/com.script/Android runtime，闭包不可独立执行（kotlinc 通道串行
约束）。「上游语义人工推导 + SourceScopeBindings 重放 + vm 沙箱语义对拍」，向量逐条带上游 file:line（§2）。
等价性证据为**弱化形态**——不等于与原 Android 实现等价；设备侧回归由 Lead 构建树门禁兜底。

## 证据边界

js-host-source-scope-a3 证据边界：golden = 上游 BaseSource/SharedJsScope/BookSourceExtensions 语义人工推导
oracle + SourceScopeBindings 重放 + vm 共享 scope 语义对拍（10 向量）——**不等于**与原 Android 实现等价；
js-host-source-scope-a3 失效范围见 §3（per-jsLib 隔离 / 键函数替换 / infoMap 方法面 / jsLib URL 下载 /
实体引用绑定）；设备回归项由 Lead 构建树门禁兜底。

## 复现

```bash
node cases/_shared/runner.mjs --case js-host-source-scope-a3
apk2hap verify-fidelity --golden cases/js-host-source-scope-a3/golden.json --actual out/js-host-source-scope-a3/actual.json --key scenario --items pages --field text --json
node cases/js-host-source-scope-a3/poison.mjs
```

golden.json sha256: b951c7904df95a3c800de12d07d3eb20e5b955c94f8a7b611513b21be4756b97
