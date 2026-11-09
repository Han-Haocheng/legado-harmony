# 备份与恢复

导出/导入书签、替换规则、阅读设置。

## 格式

**单文件 JSON**（`.json`），结构：

```json
{
  "version": 1,
  "exportedAt": 1762700000000,
  "bookmarks": [ { "time": 0, "bookUrl": "", "chapterIndex": 0, "chapterName": "", "content": "" } ],
  "replaceRules": [ { "name": "", "pattern": "", "replacement": "", "isRegex": true } ],
  "readConfig": { "fontSize": 18, "lineHeight": 1.6, "theme": 0, "showChapterTitle": true }
}
```

字段名与上游 `help/storage/Backup.kt` 里 `bookmark.json` / `replaceRule.json` 的键保持一致，
便于后续做 ZIP 容器兼容。

**与 Android 端不互通**：Android 备份是 ZIP（内含多个 JSON），鸿蒙端 v1 只做单文件 JSON。
将来接 ZIP 时只需换容器，内容结构不用改。

## 行为

- **导出**：弹出系统保存框，文件名 `legado-harmony-backup-YYYYMMDD-HHmm.json`
- **恢复**：弹出文件选择框，只接受 `.json`；**覆盖**现有书签与替换规则（先清空再写入），并应用阅读设置
- 限制：备份文件 > 8 MB 直接拒绝（防呆）
- 恢复失败不会留下半套数据：解析在写库之前完成，格式不对直接抛错

## 代码

| 文件 | 职责 |
| --- | --- |
| `service/BackupService.ets` | 组装 / 序列化 / 解析 / 文件读写（picker + fileIo） |
| `pages/Index.ets` | `openBackup`（确认框）、`doExport`、`doImport` |
| `view/BookshelfView.ets` | 顶栏「备份」入口 |
| `data/*Repository` | 新增 `queryAll` / `deleteAll` 供备份恢复使用 |

## 未验证

- 真机上的保存框/选择框授权行为（picker 返回的 URI 读写权限时长）
- 大备份（接近 8 MB）的读写耗时
