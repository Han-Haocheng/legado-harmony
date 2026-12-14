# 发现页（ui/main/explore）

上游：`app/src/main/java/io/legado/app/ui/main/explore/`（ExploreScreen 的 UI 重生长，#176 删旧宿主后本目录 = FindScreen.ets 页签屏 + ExploreSourcePage.ets 源二级页）。

## FindScreen.ets —— 选中分组持久化（2026-12-13 用户令，issue #183）

需求原话：「保证下次打开后依旧是对应位置」——发现页左侧分组选中态冷启/重启后保持。

- **机制（复用，不建第二套存储）**：AppConfigStore settings 单存储，与书架 `shelfLayout`/`shelfSort`/`bookshelfSelectedGroupId` 同一存储文件、同一条写链（PendingOverlay overlay 立即生效 → SettingsWriter 串行落盘）。复用族已在 `docs/facts/reuse-index.json` 登记（`findGroupPersist`）。
- **键**：`explore_selected_group`，值 = 侧栏 GroupRow.key（`''` = 全部、`'__ungrouped__'` = 未分组、其余 = 分组名）。键常量 `KEY_SELECTED_GROUP` 放本文件使用点：PreferKey.ets 是 gen-settings.mjs 生成物（只转上游 PreferKey.kt，手补键会被再生成清掉），本键为本端 app-only 键，与 `HomepageSettingsRepository` 的 `KEY_HOMEPAGE_SOURCE_HIDDEN` 同先例。
- **写入时机**：用户点侧栏分组即写（`applyGroup` → `AppConfigStore.putString`），不做延迟批量。
- **读取时机**：`aboutToAppear` → `loadAll` → `buildGroupRows` 之后 `restoreSelectedGroup()`：存值在 groupRows 里校验存在性；命中 → 恢复选中态；失效（分组被删 / 键损坏）→ 回落默认第一组「全部」并 `AppConfigStore.remove` 清键，不摆假选中。
- **滚动定位**：恢复选中后 `scheduleGroupScroll()` 把侧栏 List（专用 Scroller）`setTimeout` 一帧后 `scrollToIndex(target)`（分组行渲染完再滚，直接滚按旧下标；BookTocScreen 同款形态）。
- **断言读数**（hilog 过滤 `FindScreen`）：
  - `FindScreen.groupRestore: stored=… restored=… rows=…`——写→读回环：stored（存值）== restored（读值）== 恢复选中项即回环一致；
  - `FindScreen.load ok: … selectedKey=…`——冷启恢复后的生效选中。
- **@Preview 不受影响**：持久化全部在宿主组件 FindScreen 的方法内；预览段（文件尾 PreviewFindScreen 等）mock 直填、不触 AppConfigStore，构建与预览行为不变。
- **验收命令**（分支内自验）：`node scripts/check-ui.mjs`、`node scripts/check-no-dup.mjs`、`node scripts/find-reuse.mjs 分组持久化`、`git diff --check`、`bash scripts/build.sh`（RC=0 硬门）。

## #281/#282 源列表元信息列 + 启停 + 批量模式；书源管理页移除（2026-12-14，worktree dsm3）

- **列表口径**：`getAll()` 全量（含停用源），显示序仍 custom_order asc（issue #280 口径不变，
  getAll/getAllEnabled 同序）；卡片副行 = 「可用/停用」（`source.enabled`）+「书源类型」
  （`bookSourceType` → `BookSourceType` 文案），既有字段读库，无新表/新查询。
- **⋮ 菜单七项**：置顶/编辑/搜索/登录/启停/刷新/删除；启停 = `BookSourceRepository.setEnabled`
  （既有实现复用），动作后 `loadAll()` 重读；规则说明 sheet 的「去书源管理」按钮改「停用/启用此源」。
- **批量模式（#282）**：入口 = 顶栏 ⋮「批量管理」（`ShellMenuController` `'open_explore_batch'`）或
  长按源卡片（进入并选中该行，书架 P4 同口径）；功能行 = ✕/计数/全选/反选/启用/停用/删除
  （issue #303 起与书架共用 `SelectionTopBar` 统一版式：✕ 关闭 + 「已选择N项」+ 弹性空白 + 功能组，
  官方符号 + 40vp 热区 + 无障碍文本）；勾选态 = AppCheckbox
  （BookItem editMode 同款）；批量动作复用 `deleteMany` / `setEnabledBatch`；计数迁入页内动作行
  （issue #303，`shellMenuKeys=[]`，退出恢复 `'发现'` + `FIND_MENU_KEYS`）；残留防护 =
  `onVisibleAreaChange` + `UIObserver navDestinationUpdate`（ON_HIDDEN）双通道 +
  `sourcesRefreshTick`/切组清空。
- **书源管理页移除（#281-3）**：删 `ui/book/source/manage/`（View+Model）、页面栈宿主
  `BookSourceRouteScreen`、路由壳 `BookSourceManageRouteScreen`；摘 `ROUTE_BOOK_SOURCE_MANAGE` +
  `BookSourceManageParam` + 全部入口（我的页行/搜书页书源钮/书架管理书源钮/全局搜索发现域回调/
  本屏 ⋮）；编辑二级路由 `ROUTE_BOOK_SOURCE_EDIT` 保留（`BookSourceEditRouteScreen` 直接宿主
  `BookSourceEditView`），源登录 `ROUTE_SOURCE_LOGIN` 保留（占位页）。上游职责对照见 PR 正文。
- **未验证项（模拟器不可用）**：本批交付静态证据 + `bash scripts/build.sh` RC=0；列表列渲染、
  启停、批量勾选/删除/启停、残留防护的设备点检待模拟器恢复后补（PR 正文列清单）。
