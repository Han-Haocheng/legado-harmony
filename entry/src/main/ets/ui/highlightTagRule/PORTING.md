# ui/highlightTagRule 移植进度（视图侧）

上游：`ui/highlightTagRule/HighlightTagRuleScreen.kt`（约 330 行）+ EditSheet + ViewModel。

## 字段口径（与上游实体一致，5 列，无颜色）

上游 `data/entities/HighlightTagRule.kt:8-15`：`id`(Long，主键，默认 `System.currentTimeMillis()`)、`title`、`pattern`、`enabled`、`order`。
本端 `data/entities/HighlightTagRule.ets:7-11` 与 `data/AppDatabaseSchema.ets:435` 的 DDL 同为这 5 列。

- [x] 1. 列表（highlightTagRuleRepository.flowAll）
- [x] 2. 启用开关（update，落 enabled 列）
- [x] 3. 新建（id = Date.now()、title、pattern、enabled=1、order=items.length）
- [x] 4. 编辑（bindSheet，改 title/pattern，update）
- [x] 5. 删除（delete）
- [x] 6. 批量启用/禁用（enableByIds / disableByIds）
- [ ] 7. 导入/导出（在线导入、JSON 导出、剪贴板字符串导入）：不可用 —— assets 未随包，剪贴板读取无权限兜底
- [ ] 8. 拖拽排序：不可用 —— 上游 ReorderableSelectionItem，本端不引第三方拖拽；order 字段保留
- [ ] 9. 阅读页着色联动：属 view/** 写域，不在本屏范围

## 断言（sqlite3，5 列）

```sql
select id, title, pattern, enabled, order from highlight_tag_rules order by order;
```

期望：新建后多一行，`id` 为毫秒时间戳、`title`/`pattern` 与输入一致、`enabled = 1`、`order = 0`（首条）。
颜色不属于该实体，产品若要颜色需另立需求卡（上游无此语义）。
