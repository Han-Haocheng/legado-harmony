# ui/highlightTagRule 移植进度（视图侧；2026-12-13 二级页重写）

上游：`ui/highlightTagRule/HighlightTagRuleScreen.kt`（约 330 行）+ `HighlightTagRuleEditSheet.kt` + ViewModel/Contract。

## 形态（2026-12-13 用户令重写）

- 页面骨架 = `ui/common/SecondaryPage.ets`（#230 全仓唯一二级页模板）：返回 + 左对齐页名「标签管理」，
  数值全部官方推荐值 / HosTokens 系统令牌（56vp 栏高、24vp 图标、48vp 热区，不自造坐标）。
- 形态 = **tags + rules 双分区**（官方 `Tabs`（BarPosition.Start）+ `TabContent` 承载，ux-design
  子页签/chipsgroup 同族；不引第三方、不手拼脚手架）：
  - **标签（tags）**：现有自定义标签真源 = `book_groups` 表（`AppModule.bookGroupRepository.flowAll()`，
    `groupId > 0` 才是标签；0 =「全部」、负 id = 内置虚拟组，与 `BookshelfScreen.customTagIds` 同口径，
    不摆假数据）。支持新建（`insert`，位号 DAO `getUnusedId` 分配）/ 重命名（`update`，同名拒绝）/
    删除（确认弹窗给出影响面 = `bookGroups.countByGroup()` 组内书数；`bookGroups.delete`）。
  - **规则（rules）**：高亮标签规则 `HighlightTagRule`（id/title/pattern/enabled/order 5 列）+
    Search 过滤（标题/正则包含，纯视图过滤）。
- 旧编辑器（PageScaffold + AppBar + bindSheet 三键面）**同 PR 删除**（替换即删除）：本文件覆盖整页重写，
  无第二套并存；`PageScaffold`/`AppBarAction` 引用随之移除。

## 字段口径（与上游实体一致，5 列，无颜色）

上游 `data/entities/HighlightTagRule.kt:8-15`：`id`(Long，主键，默认 `System.currentTimeMillis()`)、
`title`、`pattern`、`enabled`、`order`。本端 `data/entities/HighlightTagRule.ets:6-12` 与
`data/AppDatabaseSchema.ets:435` 的 DDL 同为这 5 列。

## 功能点清单（勾选制）

规则区（上游功能点 1–6 + 8）：

- [x] 1. 规则列表（`highlightTagRuleRepository.flowAll`，按 order 升序）
- [x] 2. 启停开关（`update`，落 `enabled` 列；Toggle = ArkUI 标准件）
- [x] 3. 新增（`insert`；`id = Date.now()`、`enabled = true`、`order = items.length` 追加末尾）
- [x] 4. 编辑（bindSheet 编辑器：改 title/pattern，`update` 保留原 enabled/order）
- [x] 5. 删除（编辑器内「删除」+ 确认弹窗，说明影响面 = 该正则的阅读页着色停止；`delete`）
- [x] 6. 批量启用/禁用（`enableByIds` / `disableByIds`，按 Checkbox 勾选；全选作用于当前过滤结果）
- [x] 6b. 规则即时过滤（`Search`，按标题/正则包含；本端补的视图能力，不改库）
- [x] 8. 拖拽排序：**官方组件承载**（`List` `onItemMove`（SDK list.d.ts:1713 @since 7）+
      `ForEach` `onMove`（common.d.ts:25854 @since 12）——官方拖拽排序属性，非自研手势；
      过滤态禁用（`onMove(undefined)`）保证索引与 `this.rules` 对齐；`moveOrder` 落库 order = 0..n-1）
- [ ] 7. 导入/导出：不可用 —— 上游走 HighlightRuleAssetTransfer / 剪贴板；本端 assets 未随包、
        剪贴板读取无权限兜底，只保留数据层 transfer 接口（ui 侧不摆假按钮）
- [ ] 9. 阅读页着色联动：不在本屏范围（view/** 写域），本屏只维护规则数据

标签区（#183 设计账「标签管理重设计为 tags + rules」；上游无独立二级页，书架 groupSheet 形态收编）：

- [x] T1. 标签列表（bookGroupRepository.flowAll + bookGroups.countByGroup 书数列）
- [x] T2. 新建标签（bookGroups.insert；同名拒绝）
- [x] T3. 重命名标签（bookGroups.update；BookGroup.copyOf 后只改 groupName）
- [x] T4. 删除标签（确认弹窗含影响面书数；bookGroups.delete，组位随删、书回「全部」）
- [x] T5. 标签落库即广播 `shelfRefreshTick`（MainNavigator.requestShelfRefresh 唯一既有通道），
      书架 `BookshelfScreen.ets:110` `@Watch('onShelfRefreshTick')` 立即重载；本页自身经同键
      重读分组（不第二次读库）。**即时反映机制选型**：复用既有 tick 广播键（一个键一个语义），
      不订阅化、不造第二广播——数据层 `flowAll()` 是一次性 Promise 快照（API 映射约定：
      `Flow → Promise`），无响应式流可承载订阅化。
- [ ] T6. 手动移书入口：不属本页（③已由批量规格隐含回答：书架 SelectionTagSheet 勾选式批量加/移标签）

## 即时反映（2026-12-13 补充令，PR「即时反映」节同源）

- **范围**：本页标签增/删/改 + 书架批量面（SelectionTagSheet/SelectionActionBar，#220）加/移标签，
  生效后书架（标签条与书卡分组过滤）立即更新，不依赖重进页面。
- **机制**：统一既有 `shelfRefreshTick` AppStorage 键。本页标签写路径成功后
  `MainNavigator.requestShelfRefresh()`；书架侧 `writeBooksTag`（BookshelfViewModel.ets:311-339）本就
  `await this.load()`——本页与其共用同键，禁再造新广播键。
- **断言读数**：本页标签动作后 `shelfRefreshTick` 自增 1（AppStorage 读数）；书架 `load()` 后
  `state.groups` 重读（分组名/书数与库一致）。SelectionTagSheet 的批量加/移由宿主
  `handleTagToggle → ViewModel.writeBooksTag` 落库，`load()` 在同函数尾（读数可查）。
- **#229 双 load 登记**：`BookshelfScreen.onShelfRefreshTick`（:299-302）实测两次 `this.viewModel.load()`
  连调（本会话读 ：298-302 证据）；修复属 BookshelfScreen 写域（search-l2 在飞，禁碰）——
  已回报 Lead 协调，不在本 PR 改。

## 断言（每动作落库行数/字段，sqlite3 可复算）

```sql
-- 规则（5 列）
select id, title, pattern, enabled, order from highlight_tag_rules order by "order";
-- 标签（book_groups）
select group_id, group_name, "order" from book_groups where group_id > 0 order by "order";
-- 影响面（删除前确认框读数来源）
select group_id, count(*) from books group by group_id;
```

期望：新建规则多一行（`id` 毫秒时间戳、`enabled = 1`、`order` = 追加前行数）；编辑不改 enabled/order；
删除后行数 −1；`enableByIds`/`disableByIds` 后勾选行 `enabled` 翻转；拖拽后 `order` 重排为 0..n-1
连续。标签新建/重命名后 `book_groups` 行数/名称同步；删除标签后行数 −1 且组内书的 `group` 位清零
（书回「全部」）；每次标签写库成功后 `shelfRefreshTick` 自增（书架重载读数）。

颜色不属于该实体，产品若要颜色需另立需求卡（上游无此语义）。
