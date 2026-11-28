# case: book-group-repository（S 档切片，M1 数据层第一批）

> **证据边界**：golden 由 3 个手写边界 stub 驱动（`kotlinx.coroutines.flow.Flow` 的替身、
> `io.legado.app.data.dao.BookGroupDao` 的接口与默认方法、`io.legado.app.data.entities.BookGroup` 的数据类）。
> 它证明「TS 转写与**该替身语义**逐项一致」，**不等于**与原 Android 实现等价：真实 Room 的 @Query SQL、
> 数据库约束、Flow 的冷流语义与并发调度都在证据范围外。

## 范围

| 项 | 值 |
|---|---|
| 上游 | `app/src/main/java/io/legado/app/data/repository/BookGroupRepository.kt`（56 行） |
| 闭包口径 | `minimal`：**3 文件 / 241 行**（include 1 = 56；coupled 2 = 86+99），closureSha256 `ba7c7221c23ed3a865b808709c21db33d010b10d6ee8e1eb81d143bcf8ebf635` |
| 闭包 root | `--root <repo>/app` 缩根；未解析符号只有 1 个 external（`kotlinx.coroutines.flow.Flow`），internal 0 |
| 边界 stub | 3 个（Flow 替身 / BookGroupDao 接口 + 默认方法 / BookGroup 数据类），无 replacement |
| 场景 | 10 个 / **14 项**（flow 三入口、update/insert/delete 转发、getUnusedId 位算法、getMaxOrder、getByID 命中与未命中、getIdsSum、getGroupNames 两档、clearCover） |
| 转写产物 | `src/store.ts`（薄转发 + DAO 默认方法口径）、`src/replay.ts`（同场景重放） |
| 期望数字 | fidelity **100%（14/14 项、10/10 场景、MISSING 0）**；adapt 残留 **0**；diff 漂移全 0；`case --json` → `pass=true counts={pass:7,warn:0,fail:0,skip:0}` |

## 复现

```
cd harmony
PATH="$HOME/.local/bin:$PATH" apk2hap case --case "$PWD/cases/book-group-repository" \
  --refs "/mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs" --json

node harmony/scripts/gate-harmony-slice.mjs --case book-group-repository --refs /mnt/d/Project/legado-with-MD3/harmony/.tmp-work/refs --json   # 一键门禁（conventions + case.ts + adapt）
```

`prepare.mjs` 干净检出即可自举：闭包缺失时就地调 `extract-closure`（`APK2HAP_BIN` → `~/.local/bin/apk2hap`），
随后 fail-closed 体检（closureMode=minimal、files=3、internal unresolved=0、manualExtractions=2、entry 在闭包内）。
`freeze.mjs` 把本次 `gen-golden` 产物冻结成 case 目录下的 `golden.json`（提交物；`out/` 下只是当次输入）。

## 转写面（重要）

| 文件 | 是否转写 | 说明 |
|---|---|---|
| `BookGroupRepository.kt` | 是，全量 12 个方法 | `src/store.ts` 逐方法对齐；`flow*` → 带行数的 Flow 替身，suspend → 同步（stub 直接执行块） |
| `BookGroupDao.kt` | 否（边界 stub） | Room 注解与 @Query SQL 属平台面；只保留成员与 3 个接口内默认方法（replaceAll / isInRules / getUnusedId），供 harness 触发 |
| `BookGroup.kt` | 否（边界 stub） | 去掉 Room/Parcelable/@Parcelize 与 android 依赖；保留字段默认值、companion 常量、getRealBookSort、equals/hashCode；**未保留** `getManageName(context)`（要 Context + R.string，属视图侧，仓库层不调用） |
| `kotlinx.coroutines.flow.Flow` | 否（边界 stub） | 只保留类型；收集/变换语义不在本切片 |

结论：**golden 覆盖仓储层转发与 DAO 默认方法口径，不覆盖 SQL、Flow 冷流、并发与 Room 事务。**

## 产品接入

| 产品文件 | 对齐关系 |
|---|---|
| `harmony/entry/src/main/ets/data/BookGroupRepository.ets` | 1:1：类名 + 12 个方法名逐条对齐；差异只在实现形态（Flow→Promise、同步属性→Promise、vararg→数组） |
| `harmony/entry/src/main/ets/data/dao/BookGroupDao.ets` | 按上游 DAO 方法面补齐：queryShow / querySelect / getByID / getByName / insertAll / updateAll / deleteRange / deleteEverything / idsSum / maxOrder / canAddGroup / enableGroup / getGroupNames / clearCover / getUnusedId / isInRules |
| `harmony/entry/src/main/ets/data/BookGroupDaoImpl.ets` | 上述方法的 RDB 实现；SQL 逐条照抄上游 @Query（列名按本端 schema：order → sort_order） |
| `harmony/entry/src/main/ets/di/AppModule.ets` | 新增 `bookGroupRepository` 懒装配 getter（与既有 `bookGroups` DAO 并存，M2 书架走仓储） |

产品侧偏差（实现形态，不是语义改动）：

1. 上游 `Flow<List<BookGroup>>` → `Promise<BookGroup[]>`（本端没有 Flow 通道）；
2. 上游同步属性 `val idsSum` / `val maxOrder` → `async` 方法；
3. 上游 `delete(vararg)` 只按主键删；本端既有 `delete(groupId)` 还会把书迁回「全部」，两者并存，仓库层走 `deleteRange`（与上游一致）；
4. `getUnusedId` 的 `id.shl(1)` 写作 `id * 2`（避免 JS 32 位位运算截断；分组 id 远小于 2^31）。

## 编译自检

`assembleHap`（cwd=harmony，18s）：`Finished :entry:default@CompileArkTS` 通过、`ArkTS:ERROR` 计数 0；
仅 `Failed :entry:default@SignHap`（DevEco 自动签名 profile 不接受本机路径，属环境问题，与本切片无关）。

