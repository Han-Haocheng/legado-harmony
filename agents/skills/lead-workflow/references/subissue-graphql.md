# sub-issue 挂载（指针页）

本页**只放指针**：模板、扫描归组表、防重机制、验证读数全部单源在 docs/facts/subissue-migration.md，此处不复制（AGENTS.md §5.1：同一事实只许一处）。

| 要什么 | 去哪 |
| --- | --- |
| 为什么用原生 sub-issue、归组现状读数 | docs/facts/subissue-migration.md §1 |
| 怎么扫出该挂的子项（正文首行 Goal: #N 判定） | 同上 §2 |
| GraphQL 挂载模板（addSubIssue，输入字段名 issueId） | 同上 §3 |
| 防重（先查后挂，按 nodes[].number 过滤） | 同上 §4 |
| 挂载后验证读数口径 | 同上 §5 |

操作顺序（只是调用次序，模板仍以上页为准）：

1. 一次查询同时取父与子的 node id，以及父的 subIssues { totalCount nodes { number } }；
2. 已有子项跳过，其余逐条 addSubIssue；
3. 复查父的 totalCount 与归组表一致。

本仓 gh 前置（同上页 §0）：export XDG_CACHE_HOME=/mnt/d/Project/legado-harmony/.tmp-work/ghcache
