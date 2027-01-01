# ui/book/readRecord —— 阅读记录（上游 ui/book/readRecord/ 2,431 行 + 相关用例）

> 上游路径：`app/src/main/java/io/legado/app/ui/book/readRecord/`
> 本目录职责：阅读记录的三种视图（汇总 / 时间线 / 最后阅读）、时长统计、总览页。

## 1. 上游结构（逐文件行数）

| 上游文件 | 行数 | 本端对应 | 状态 |
|---|---|---|---|
| `ReadRecordScreen.kt` | 1,666 | `ReadRecordScreen.ets` | 已移植（三视图 + 多选 + 搜索 + 操作面板 + 修复提示） |
| `ReadRecordViewModel.kt` | 385 | `ReadRecordViewModel.ets` | 逐方法移植（intent 全量） |
| `ReadRecordOverviewScreen.kt` | 547 | `ReadRecordOverviewScreen.ets` | 已移植（周期 + 日期导航 + 统计宫格 + 柱状图 + 排行） |
| `ReadRecordOverviewViewModel.kt` | 109 | 合入 `ReadRecordOverviewScreen.ets` | 状态 + 周期/日期动作 |
| `ReadRecordFormatter.kt` | 15 | `ReadRecordFormatter.ets` | 逐函数移植 |
| `component/ReadRecordStats.kt` | 109 | `ReadRecordCharts.ets`（ReadRecordStatsCard） | 已移植 |
| `component/ReadRecordCharts.kt` | 181 | `ReadRecordCharts.ets`（ReadingTimeBarChartCard） | 已移植（含最大值对齐分档） |
| `domain/usecase/readRecord/GetReadRecordOverviewUseCase.kt` | 176 | `domain/usecase/readRecord/GetReadRecordOverviewUseCase.ets` | 逐行移植（2027-01-02 issue #652 归位到上游规范路径，旧 ui 位置删除） |

上游这两个目录合计 3,012 行；加上 use case 与实体后本波次覆盖的阅读记录逻辑约 3,200 行。

## 2. 本端文件

| 文件 | 职责 |
|---|---|
| `ReadRecordModels.ets` | DisplayMode / ReadPeriod / 三个实体视图 / UiState / ReadRecordDate（本地日期工具，对齐 java.time.LocalDate 用法） |
| `ReadRecordFormatter.ets` | 阅读时长格式化（"1天2小时3分钟4秒"/"0秒"）与上游各 format 字符串 |
| `ReadRecordDataSource.ets` | 数据端口（对齐 ReadRecordRepository 的读写契约）+ 书籍表兜底实现 |
| `ReadRecordViewModel.ets` | 上游 ViewModel 的状态机：搜索 / 视图切换 / 日期过滤 / 增删改 / 合并 / 修复 |
| `ReadRecordCharts.ets` | 统计宫格 + 阅读时长分布柱状图两个卡片 |
| `ReadRecordScreen.ets` | 阅读记录页 |
| `ReadRecordOverviewScreen.ets` | 总览页 |
| `ReadRecordRouteScreen.ets` | 路由宿主：列表 ↔ 总览 |
| `verify/check-readrecord-logic.mjs` | 纯逻辑冒烟（日期 / 格式化 / 时段切分 / 会话合并 / 总览三口径） |

## 3. 数据边界（重要，不伪造）

上游数据层是 `data/repository/ReadRecordRepository.kt` + 三张表（readRecord / readRecordDetail / readRecordSession）。
鸿蒙端实体已就位（`data/entities/ReadRecord*.ets`），但 **ReadRecordDao / ReadRecordRepository 尚未移植**
（`docs/dev/harmony-data-layer-port.md` 的「缺」列表：ReadRecordDao 需要先补投影类型）。

因此当前实现 `ReadRecordBookSource` 只用**真实可用**的书籍数据：

| 数据 | 来源 | 口径 |
|---|---|---|
| 总阅读时长 | Σ `Book.readTime` | 真实（BookRepository.addReadTime 累加） |
| 最后阅读视图 | 每本书一条（书名/作者/累计时长/最后阅读时间） | 真实，等价上游 readRecord 表 |
| 汇总视图明细 | 每本书一条，日期 = 最后阅读日 | 时长是**该书累计**，不是当日时长 |
| 时间线（阅读时段） | 空 | 时段表没有数据来源；页面给空态并说明 |
| 删除/清空/合并/修复 | 返回 false | 页面在 `mutationsAvailable=false` 时给出明确提示，不静默失败 |

换掉 `ReadRecordDataSource` 的实现（DAO 落地后）即可点亮全部功能，上层 ViewModel 与页面不用改。

## 4. 复跑

```bash
node harmony/entry/src/main/ets/ui/book/readRecord/verify/check-readrecord-logic.mjs
```

最近一次：全部通过（日期工具 / 时长格式化 / 时段按日切分 / 连续会话合并 / 总览三口径）。

## 5. 遗留

- ReadRecordDao（三张表）与阅读器运行时写入会话未移植 —— 数据层依赖，不在本域；
- 上游的合并（多设备同名记录合并）、修复（身份碰撞/重复时段）需要写能力，DAO 落地后接；
- 日历热力图（上游 HeatmapCalendarSection）本轮只保留数据（dailyReadCounts/dailyReadTimes），
  未画热力图；等时段数据接入后再补可视化，避免展示空图。
