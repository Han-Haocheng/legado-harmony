# cases/js-host-cache-f1 —— L3 cache 宿主面 golden（A2-F1）

Goal: #183（书源 JS 解析与发现/订阅空白 → A2 L3 宿主对象面，方法族 1/多：cache.*）。

## 1. 被测对象与边界

- 实现：`entry/src/main/ets/help/CacheManager.ets`（上游 `help/CacheManager.kt` 的数据面对应物：
  memoryLruCache + CacheManager + AppCacheManager.clearSourceVariables + WebCacheManager 同步门面）
- 接线：`service/jsengine/JsHostBridge.ets`（cache.* 方法族 13 条）+
  `service/jsengine/JsPurePrelude.ets`（JS 侧 `cache` 全局对象，方法名与上游 CacheManager 逐字一致）
- replay 通道：`.ets → .ts`（只改 import 后缀）+ 本地 shim（fs=内存文件系统、hilog=noop、
  util.TextDecoder=最小实现），Node 26 type-stripping 直跑（AGENTS §7 口径）。
- 判据：`apk2hap verify-fidelity --key scenario --items pages --field text` →
  verdict=PASS / fidelityPct=100 / totalItems=31；阳性对照 = 篡改 1 个向量必须 FAIL（防 fail-open）。

## 2. golden 向量 → 上游出处（人工推导，非 kotlinc 执行产物）

| 向量（场景内行） | 上游依据（help/CacheManager.kt @ 2e2c63c） |
|---|---|
| s1 memory roundtrip（putMemory/getFromMemory/deleteMemory + 门面同图） | L15-22 memoryLruCache；L89-99 putMemory/getFromMemory/deleteMemory |
| s2 put/get/delete（写内存+DB、删三处） | L52-71 put；L102-131 get；L196-200 delete |
| s3 typed getters（put 后 getInt/getLong/getDouble/getFloat 解析 + 覆盖语义） | L152-186 getInt/getLong/getDouble/getFloat |
| s4 文件段（putFile/getFile/getByteArray/覆盖/删除清文件） | L188-195 getByteArray/putFile/getFile → ACache |
| s5 clearSourceVariables 四前缀逐字（v_/userInfo_/loginHeader_/sourceVariable_） | AppCacheManager L27-35 |
| s6 LRU 50MB 访问序淘汰 + putMemory 刷新 recency | L15-22 LruCache(50MB) + androidx LruCache 语义 |

golden 笔误修正记录（不改判据，只修推导笔误）：
1. s2「memory hit after put」：golden 初版误写 `v-hello`，上游语义 put('k2','hello') 内存即存 'hello'，修正为 `hello`。
2. s4「getByteArray(filekey)」：golden 初版误写 `content-1`；上游 getAsBinary 读**当前**文件内容，
   前一步已 putFile 覆盖为 content-2，修正为 `content-2`。

## 3. 本批缺口（1:1 缺口语明，失效范围写清）

1. **DB 段**：上游 appDb.cacheDao 同步 Room；本端 CacheDao 是 Promise（data 层既定形态）→ 同步面
   「内存常驻 + initCacheWarmup 预热 + fire-and-forget 写」。失效范围：进程内一致性成立；
   跨进程持久化等设备接线后回归。
2. **getInt/getLong/getDouble/getFloat**：上游先查内存 Int/Long/… 实例快路径（JS 可达面值恒为字符串，
   快路径不可达），本端等价为字符串段解析；上游 get(key,true) 只查 DB，本端 onlyDisk=true 只查文件段
   （缺口 1 的替代面）。
3. **ACache 字节头**：上游 Utils.newStringWithDateInfo 的精确字节排布不照抄，本端自定
   ADATE01 魔数格式（见 CacheManager.ets 文件头）。失效范围：上游手工写入的缓存文件不被本端识别。
4. **saveTime 过期路径**：文件段过期判定逻辑已实现（绝对时刻头），golden 未覆盖（不可注入时钟），
   设备回归项。
5. **LRU 容量常量 50MB**：golden 覆盖了淘汰行为（s6 用 60MB 触发），容量值本身不测。
6. **QueryTTF / queryTTFMap**：不搬（本端无 QueryTTF 类型，C 类字体链未移植），AppCacheManager 只保留
   clearSourceVariables——上游同文件其余对象随字体链另批移植。

## 4. 为什么不是 kotlinc golden

上游 CacheManager 依赖 Room（appDb）、ACache（Android Context）、androidx LruCache——闭包无法脱离
Android 运行时独立执行，kotlinc 通道在本环境不可用（资源约束：串行）。本 case 用「上游语义人工推导
+ 实现重放对拍」通道，向量逐条带上游 file:line（§2）；这是等价性证据的**弱化形态**（声明见 §3），
设备侧回归由 Lead 的构建树门禁兜底。


## 证据边界

js-host-cache-f1 证据边界：golden = 上游 CacheManager.kt 语义人工推导 oracle + 产品 CacheManager.ets→.ts 重放对拍（31 向量）——**不等于**与原 Android 实现等价；
js-host-cache-f1 失效范围见 §3（DB 段 Promise 化 / ACache 自定字节头 / saveTime 过期路径 / QueryTTF 不搬）；设备回归项由 Lead 构建树门禁兜底。

## 复现

```bash
node cases/_shared/runner.mjs --case js-host-cache-f1
apk2hap verify-fidelity --golden cases/js-host-cache-f1/golden.json --actual out/js-host-cache-f1/actual.json --key scenario --items pages --field text --json
node cases/js-host-cache-f1/poison.mjs
```

golden.json sha256: 89e5fed0f4b2bd0c86098031c5c40e7fe2eb8aa7314b8d5fdcc4fa936efd13f3

