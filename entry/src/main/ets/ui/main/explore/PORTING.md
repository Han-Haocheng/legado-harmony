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
