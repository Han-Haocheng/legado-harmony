# case: book-detail-wave2-models

书籍详情 Wave2 模型补齐四族的等价性 golden（issue #112 Wave2 A1/A2）；2027-01-02 由 #642（model 批 M-2）就地续接 RuleData.kt 一族：

1. **Book 变量协议**（BaseBook.kt:19-40 + RuleDataInterface.kt 整文件）：
   putVariable / getVariable / putCustomVariable / getCustomVariable / putBigVariable / getBigVariable。
2. **BookSource.getDisplayVariableComment**（BookSource.kt:246-252）。
3. **BookSource 源变量键形**（BaseSource.kt:232-278 的 CacheManager 面，setVariable/getVariable）。
4. **ReadRecordRepository.getBookCopyReadTime**（ReadRecordRepository.kt:232-239，副本维度时长求和）。

对应产品落点（同一 PR 内的 1:1 面）：

- entry/src/main/ets/data/entities/Book.ets（变量六方法 + readVariables/writeVariables）
- entry/src/main/ets/data/entities/BookSource.ets（getDisplayVariableComment + setVariable/getVariable/putVariable + 临时变量默认 + getKey）
- entry/src/main/ets/data/repository/ReadRecordRepository.ets + data/ReadRecordRepositoryImpl.ets（getBookCopyReadTime）

## 覆盖面

12 场景（harness/Main.kt 与 src/replay.ts 一一对应；s1–s9 沿用原 9 场景，s10–s12 为 #642 新增的 RuleData 场景）：

| # | 场景 | 断言 |
|---|---|---|
| s1 | getCustomVariable 初值 | 空串（上游 getVariable 缺省空串） |
| s2 | putCustomVariable 回读 | 值一致 + variable 列 JSON 化 |
| s3 | putCustomVariable(null) 删除 | keyExist=true + 读回空串 + 空 map JSON "{}" |
| s4 | null 删 absent key | 父接口 false → variable 保持原 JSON（Gson 不回写） |
| s5 | 多 key 序列化 | 键值对保持（排序口径）+ JSON 形态 |
| s6 | 大变量边界 | 10000/9999 字符读回长度一致 |
| s7 | getDisplayVariableComment | 空说明退 other / 非空拼换行 |
| s8 | 源变量键形与删除 | sourceVariable_<key> 键形 + null 删除后空读 |
| s9 | 副本时长求和 | sum(end-start) = 2500 |
| s10 | RuleData 小变量读写删 | 空表读 null、缺键空串、写/删返回值与 JSON 形态 |
| s11 | RuleData 大变量边界 | 10000→putBigVariable 走 variableMap 写入、10001 读回、9999 回落小变量 |
| s12 | RuleData.putBigVariable 直写删 | 单键 JSON 与删除后空表 null |

判据：verdict=PASS、fidelityPct=100、missingScenarios=0、totalItems>0。
实测（2027-01-02，分支 feat/issue-642-model-m2）：gen-golden runs=2 stable=true；
verify-fidelity verdict=PASS、fidelityPct=100（37/37 项、12/12 场景）、missingScenarios=0；
adapt-arkts --fail-on-residual 门禁无残留（1 文件转写）。

## 转写面（重要）

- **Flow 改同步值**：getBookCopyReadTime 上游返回 Flow（kotlinx combine/map），harness 与 replay
  都取单次快照求和；产品 ReadRecordRepositoryImpl.ets 同为 Promise 单次快照。
- **Gson HashMap 序改 key 排序**：上游 GSON.toJson(HashMap) 键序不定；harness（桩 GSON）与 replay 都用
  排序口径输出确定性文本。产品 Book.ets 用 JSON.stringify(plain)（插入序），JSON 对象无序故语义同形。
- **闭包子集**：Book.kt 515 行实体类不整体进闭包（只断言全文 sha + L155-157 variableMap 懒建块进闭包）；
  闭包 = BaseBook.kt 52 行整 + RuleDataInterface.kt 37 行整 + RuleData.kt 29 行整 + 4 个方法块。Book 实例方法面由
  harness SimpleBook 桩（与产品 Book.ets 同构）承载。
- **大变量文件层**：上游 RuleDataInterface 10000 字符以上走 putBigVariable 进 RuleBigDataHelp（文件）；
  本端产品与闭包桩同用内存表（C 类替身，可证范围=读写删除语义，失效范围=进程重启大变量不恢复）。
  场景 6 在桩内仍走 10000 分支，证长度边界读回一致。

## 边界桩

- stubs/boundary/CacheManager.kt：put/get/delete 三签名（内存表），只证键形与空读。
- stubs/boundary/Gson.kt：toJson(HashMap) 空 map = "{}"（上游 Gson 语义面）。
- stubs/boundary/RuleBigDataHelp.kt：putBookVariable/getBookVariable 转发（内存表）。

## M-2 续接（#642）

- s10–s12 重放树：prepare.mjs 把产品 `RuleDataInterface.ets` / `RuleData.ets` 复制为 `.ts` 落到 `cases/book-detail-wave2-models/.tmp/tree`，replay.ts 直接 import 产品真身；两份产品文件的 sha256 由 `assertProductPins` 钉住，漂移即 exit 2。
- 上游 `RuleData.getVariable()` 无参重载（返回 GSON JSON、空表 null）在 ArkTS 不能与 `getVariable(key)` 同名共存，产品沿用既有异名 `getVariableJson()`；harness 调用上游无参版、replay 调用产品异名版。
- s10/s12 的 JSON 文本比较基于 `stubs/boundary/Gson.kt` 的排序 compact stub（真实 GSON 为 pretty printing）；两场景均为单 key，产品 `JSON.stringify` 插入序与 stub 输出同形。

## 未覆盖

- Book.kt 其余 500+ 行（字段面/工具方法）由既有 golden（legado 系 case）覆盖，不在本卡。
- BaseSource.kt 其余 25 个成员（login/evalJS 等）依赖未移植层，见 BaseSource.ets 文件头 TODO。
- ReadRecordRepository 其余方法族由 read-record-repository-* 五个既有 case 覆盖。

## 证据边界

golden 基于本 case 的 stub 与替身语义：

- CacheManager / RuleBigDataHelp / GSON / Flow / splitNotBlank / JavascriptInterface 是边界桩
  （stubs/boundary/*），不是上游真实现；
- BaseBook / RuleDataInterface 是上游整文件真身（sha 由 prepare 断言）；
- 场景 6 的大变量在桩内走内存表（上游走文件层），只证长度边界读回一致；
- 等价性声明范围 =「与本案 stub/替身语义一致」（本案 stub 范围之外不作等价主张）。

## 复现

```bash
apk2hap case --case cases/book-detail-wave2-models --refs refs --json
```

## sha256

固定产物哈希（golden.json 由 freeze.mjs 从 out/case/book-detail-wave2-models/golden/golden.json 冻结）：

```bash
sha256sum cases/book-detail-wave2-models/golden.json
```
