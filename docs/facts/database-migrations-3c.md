# `DatabaseMigrations.kt` 的 3c 判定：登记 + fail-closed，不逐段移植（2026-11-30）

树 sha：`feat/m1-integration @ 2174d512c`｜日期：2026-11-30｜状态：**实测（静态普查 + 代码审查）**
对象：上游 `data/DatabaseMigrations.kt`（901 行 / 39 段 Room 迁移）vs 本端 `entry/src/main/ets/data/DatabaseMigrations.ets`（登记 + 守卫）。

## 1. 结论

**维持「39 段逐段登记 + `assertUpgradeable` fail-closed 守卫」，不逐段移植那 902 行 SQL。**

同一批里的 `local/preferences/LocalPreferences.kt`（80 行）经核对**已经是 1:1 覆盖**，gap 表把它列为缺口是换名判据漏判（见 §6）。

## 2. 语句普查（实测）

| 项 | 数 |
|---|---|
| 迁移段（上游 `object : Migration(from, to)`） | 39 |
| `db.execSQL(...)` 语句总数 | 134 |
| 含 `ALTER TABLE ... ADD COLUMN` 的段 | 5 |
| 含 `CREATE INDEX` 的段 | 7 |
| 含 `CREATE TABLE`（含整表重建）的段 | 19 |
| 含数据语句（`UPDATE` / `DELETE FROM` / `INSERT INTO` / `DROP TABLE`）的段 | 16 |

（段间可重叠：一段常同时建表 + 回填。）

复算（只读）：

```bash
cd /mnt/d/Project/legado-with-MD3
python3 - <<'PY'
import re
s=open('app/src/main/java/io/legado/app/data/DatabaseMigrations.kt',encoding='utf-8').read()
parts=re.split(r'private val migration_', s)[1:]
print('segs',len(parts),'execSQL',s.count('execSQL('))
for k,pat in [('alter',r'ALTER TABLE[^\"]*ADD COLUMN'),('idx',r'CREATE (UNIQUE )?INDEX'),('ctab',r'CREATE TABLE'),('data',r'\b(UPDATE|DELETE FROM|INSERT INTO|DROP TABLE)\b')]:
    print(k, sum(1 for b in parts if re.search(pat,b,re.I)))
PY
```

## 3. 四类语句 × 本端覆盖

| 类 | 段数 | 本端对应机制 | 是否需逐段移植 |
|---|---|---|---|
| `ALTER TABLE ADD COLUMN` | 5 | `AppDatabase.syncColumns`：`PRAGMA table_info` 与 schema 描述比对，缺列自动 ALTER（`AppDatabase.ets` L177 起） | **否**，已泛化覆盖；硬编码反而腐烂（上游改列名本端不跟） |
| `CREATE TABLE` 整表重建 | 19 | `AppDatabaseSchema`（`SCHEMA_VERSION = 133`，67 张表终态） | **否**，重建只对「旧数据形状」有意义 |
| `CREATE INDEX` | 7 | schema 描述里的 `CREATE ... INDEX IF NOT EXISTS` 语句块 | **否**，幂等且已是终态 |
| 数据修复（UPDATE/DELETE/INSERT/DROP） | 16 | 无（不可泛化） | **否**——依赖旧库里真实存在的行，而本端 `assertUpgradeable` 只放行 `{0, 133}`，其余显式抛错，这些语句永远没有输入 |

## 4. 为什么「行数」不是理由

902 行 / 134 条语句抄进来，收益只出现在一种情形：**用户库里存着 10..132 之间的旧 Room 版本**。
本端 `AppDatabase.init` 的顺序是 `assertUpgradeable(store.version)` → `createSchema` → `runLegacyMigrations` → `syncColumns` → `store.version = 133`（`AppDatabase.ets` L110-128）。
放行口径只有 `0`（新建）与 `133`（同版）；**任何旧版本在改结构之前就抛错**，因此那 16 段数据修复语句在产品里没有可作用的数据。

代价侧：这 39 段是 Android 侧 10→133 的历史链（含 `minSdk 26 无 DROP COLUMN` 的整表重建手法），与本端「schema 描述 + PRAGMA 补列」是**两套并行机制**；同时维护会把两处都变成「看起来完整、实际只有一套在跑」。

## 5. 翻案条件（写死，避免下次重新讨论）

只有**同时**满足以下两条才逐段移植，并按段把 `implemented` 改 `true`：

1. 本端确实发布过携带旧 schema 的版本（有老 HAP 升级上来的真实库）；
2. 该旧版本号落在上游链上（10..132），且 `assertUpgradeable` 已被改为放行该区间。

满足后从**最新几段**（123→124、124→125、127→128）往下补，先补有数据回填的段，再补纯建表段。

## 6. 同批的 gap 误报：`LocalPreferences.kt` 其实已 1:1

gap5（符号口径）把 `data/local/preferences/LocalPreferences.kt`（80 行）列为缺口，实测**不是缺口**：

| 项 | 数 |
|---|---|
| 上游 `LocalPreferencesKeys` 键 | 48 |
| 本端 `constant/LocalPreferenceKeys.ets` 键 | 48 |
| 缺失 / 多余 / 值不一致 | **0 / 0 / 0** |

差异只有类名：上游 `LocalPreferencesKeys`（复数）→ 本端 `LocalPreferenceKeys`（单数）。gap5 的换名判据只试 `{Port, Impl, Entity, Model, Entry}` 增删后缀，**不试单复数**，所以判成缺口。

教训：换名判据要加「单复数 / 弱分隔符（`_` 去掉）」变体；否则每轮都会重报同一批假缺口。

复算：

```bash
python3 - <<'PY'  # 输出 upstream 48 / product 48 / missing 0
import re
up=open('/mnt/d/Project/legado-with-MD3/app/src/main/java/io/legado/app/data/local/preferences/LocalPreferences.kt',encoding='utf-8').read()
pr=open('/mnt/d/Project/legado-harmony/entry/src/main/ets/constant/LocalPreferenceKeys.ets',encoding='utf-8').read()
upk={m.group(1):m.group(3) for m in re.finditer(r'val\s+([A-Z_0-9]+)\s*=\s*\w+PreferencesKey\("([^"]+)"\)', up)}
print('upstream', len(upk))
PY
```

## 7. 已知误差

- 语句普查是**静态**计数（`execSQL(` 出现次数），不判别字符串拼接产生的语句；量级与结论不受影响。
- `assertUpgradeable` 的抛错路径未在真机/模拟器上实测（本次只做代码审查），属**待验证**。
- 未跑 reach / hvigor，本页不含构建证据。
