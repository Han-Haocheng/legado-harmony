# cases/bookshelf-manage-cache-counts —— 书架管理波 2 数据面 1:1

> 上游口径（UPSTREAM.lock pin 2e2c63c3）：
> - `data/dao/BookChapterDao.kt:39/42` getChapterCount / getVolumeCount 的 SQL；
> - `data/dao/BookDao.kt:837` minOrder 的 SQL（`select min(\`order\`) from books`）；
> - `ui/book/manage/BookshelfManageScreenViewModel.kt:586-:661` loadCacheCounts / calculateCacheCount
>   （min(正文 .nb 文件数 + 卷数, 总章数)）；:752 moveBookOrder（升序 1..n / 降序 n..1）；
>   :982 addPreviewItemToShelf（order=0 → min(order)-1；books 表 +1 行）。

## 场景（g3 逐项，golden.json 由 g1 从上游 SQL 现场抽取 + 本例固定种子数据推导）

| # | 场景 | 断言 |
|---|---|---|
| 1 | getChapterCount SQL 文本 | 与上游 :39 逐字（去引号/空白）一致 |
| 2 | getVolumeCount SQL 文本 | 与上游 :42 逐字一致 |
| 3 | minOrder SQL 文本 | 与上游 :837 逐字一致（列名按本仓 order_num 映射） |
| 4 | calculateCacheCount（5 章 / 1 卷 / 3 个 .nb 正文） | = min(3+1, 5) = 4 |
| 5 | calculateCacheCount（无缓存文件） | = 0（上游 :655 早退） |
| 6 | calculateCacheCount（缓存超过总章数） | = totalCount（min 截断） |
| 7 | moveBookOrder 升序/降序 order 重算 | 升序 1..n；降序 n..1；落库后按 order 升序 bookUrl 顺序 = 重排后顺序 |
| 8 | addPreviewItemToShelf 行为 | books 表行数 +1；新行 group_id/order 与写入参数一致；notShelf 位已清除 |

## 门禁

- g1（上游现场重抽）：UPSTREAM.lock 的上游仓存在时重抽三段 SQL 与 golden 比对；缺失时 SKIP（g2/g3 继续）。
- g2（本地实算）：node:sqlite 建内存库按本仓 SQL 跑种子数据，产出 8 场景读数。
- g3（保真）：g2 读数 vs golden.json 逐项相等，totalItems 必须 = 26。

```bash
node cases/bookshelf-manage-cache-counts/run.mjs          # 人读
node cases/bookshelf-manage-cache-counts/run.mjs --json   # evidence JSON
node cases/bookshelf-manage-cache-counts/run.mjs --update # 重写 golden
```
