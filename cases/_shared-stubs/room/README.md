# room/：Room 语义替身（内存表 + 事务快照回滚）

| 文件 | 内容 | sha256（2026-11-28） |
|---|---|---|
| `Annotations.kt` | `@RoomDatabase/@Dao/@Entity(tableName, primaryKeys, indices)/@Index(value, unique)/@PrimaryKey/@ColumnInfo/@Query/@Insert/@Update/@Upsert/@Delete/@Transaction` + `OnConflictStrategy` | `8fe1215ee7b77f65551de1e1786e3c22ea396bcfc3c3a51457a1ddb39e3aca2a` |
| `Runtime.kt` | `StubTable` / `MemoryTable<T>`（LinkedHashMap 真表）/ `StubRoomDatabase`（事务进入时全表快照、异常逐表恢复） | `c546045ebae0f84e6136b50333064e815b2b81d3b960969b1daed40d58a4ea04` |

`@Query` 字符串**不会被解析**：DAO 实现由各 case 侧按上游 SQL 语义手写（见 readRecord 家族的三列表）。

## 使用规则（硬性）

1. **本目录是唯一真身。** 需要扩展语义（例如注解缺参数、MemoryTable 缺操作）时，**改这里的真身**，
   然后让所有引用它的 case 重新复制；**不要在 case 里就地改副本**，也不要另抄一份到 case 内——
   三份副本一定会分叉，事后没人能判断哪份是准的。
2. 复制方式：case 的 `prepare.mjs` 从 `cases/_shared-stubs/room/` 复制到闭包（构建期副本，不入库为第二真身）。
3. 不要在 `manual-extractions.json` 里内联复制这些文件的内容；按文件路径引用或直接复制。
4. 扩展后必须补/更新**至少一个 case 的手算 selftest**（例如 `read-record-repository-dao-stub` 的 04 场景覆盖事务回滚），
   只改桩不补证据的扩展一律不接受。

## 已知扩展记录

| 日期 | 变更 | 理由 | 回归证据 |
|---|---|---|---|
| 2026-11-28 | `@Entity` 追加 `primaryKeys: Array<String> = []` | `ReadRecord` / `ReadRecordDetail` 的上游注解用 `primaryKeys`，缺参数导致闭包编译失败 | `read-record-repository-dao-stub` 17/17 复跑通过（追加带默认值参数，既有 case 源码兼容） |
| 2027-01-02 | `@Index` 追加 `unique: Boolean = false` | data 层批 D3 的上游实体（`BgmPoolEntities.kt` / `BookKnowledge.kt` / `ReadAloudSpeech.kt` / `VoicePoolEntities.kt`）用 `Index(value = [...], unique = true)`，缺参数导致闭包编译失败 | `cases/data-d3-entities` 闭包编译通过 + golden 5 场景 / 84 项；追加带默认值参数，既有 case 源码兼容 |
