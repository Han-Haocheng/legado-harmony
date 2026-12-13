# Goal 关联升级为 GitHub 原生 sub-issue（#193 治理批）

- 状态：已实施并验证（2026-12-13，gh GraphQL v4；基线 origin/main `980db67`）
- 关联：#193（治理总卡）；父 Goal：#183 / #162 / #172 / #144
- 本页是 sub-issue 建卡规范的唯一真源：扫描归组表、挂载 GraphQL 模板与防重机制都在这里；
  `CONTRIBUTING.md` §16 只留指针，不复制模板。
- 本机 gh 需 `export XDG_CACHE_HOME=/mnt/d/Project/legado-harmony/.tmp-work/ghcache` 后再用。

## 1. 结论（归组表）

| 父 Goal | 挂载的子 issue | 数量 | 挂载后验证 |
|---|---|---|---|
| #183（UI-v2 信息架构重设计 Goal） | #189 #190 #193 #194 | 4 | `subIssues.totalCount=4`，与归组表一致 |
| #162（M2 书架管理屏 + 数据面 B3 Goal） | #183 | 1 | `subIssues.totalCount=1`，与归组表一致 |
| #172（HDS 全屏壳重做 Goal） | （无子项） | 0 | `subIssues.totalCount=0` |
| #144（M1 收口 Goal，**已关闭**） | #161 | 1 | 历史子项**只统计不挂**（父已关） |

- 挂载操作：5 笔 `addSubIssue`，全部成功（ok=5 fail=0，无失败残留）。
- 看板 Project v2 #3「legado-harmony 移植看板」item 数挂载前后均为 36——sub-issue 挂载不影响板成员。

## 2. 扫描归组（怎么得出上表）

1. 拉全量 open issue（2026-12-13 实测 37 个，落盘 `.tmp-work/ghcache/open-issues-scan.json`，未入库）：

   ```bash
   gh issue list --state open --limit 200 --json number,title,body
   ```

2. 逐个取 body **首行**，匹配 `^Goal:\s*#(\d+)` 即归到该父；首行无 `Goal: #N` 的 open issue 不挂
   （本次 31 个不挂，含 #2 #4 #7 等）。
3. 首行是文字而非编号的不构成引用，不挂：#162 首行为「Goal: （M2 目标锚点…）」、
   #172 首行为「Goal: （M2 的 Goal #162 保持开启…）」。#194 首行是 `Goal: #183`，照挂。
4. 父 issue 已关闭的引用只统计不挂：#161 首行 `Goal: #144`，而 #144 已于 2026-12-12 关闭，
   故 #161 保持独立、不作为其 sub-issue 挂载。

## 3. 挂载命令（GraphQL 模板）

**输入字段名是 `issueId`（父 issue 的 node id）**——2026-12-13 实测写 `parentId` 会被 schema 拒绝：
`missingRequiredInputObjectAttribute (argumentName=issueId)`，5 笔全部 rc=1，未产生半挂状态；改用 `issueId` 后 5/5 成功。

第一步，一次查询拿全部父/子 node id 与既有 sub-issues（防重读数同源）：

```bash
gh api graphql -f query='
query {
  repository(owner: "Han-Haocheng", name: "legado-harmony") {
    i162: issue(number: 162) { id subIssues(first: 100) { totalCount nodes { number state } } }
    i172: issue(number: 172) { id subIssues(first: 100) { totalCount nodes { number state } } }
    i183: issue(number: 183) { id subIssues(first: 100) { totalCount nodes { number state } } }
    i189: issue(number: 189) { id }
    i190: issue(number: 190) { id }
    i193: issue(number: 193) { id }
    i194: issue(number: 194) { id }
  }
}' --jq '.data.repository'
```

第二步，逐条挂载（每父的 `nodes[].number` 里已有的子项直接跳过）：

```bash
gh api graphql -f query='
mutation($i:ID!,$s:ID!){
  addSubIssue(input:{ issueId: $i, subIssueId: $s }) {
    subIssue { number } issue { number }
  }
}' -f i=<父issue的node_id> -f s=<子issue的node_id>
```

## 4. 防重机制（先查后挂）

1. 挂载前必须先取父 issue 的 `subIssues { totalCount nodes { number } }`（与 node id 同一次查询取回，见 §3 第一步）。
2. 本批挂载前实测：#183 / #162 / #172 的 totalCount 均为 0，无既有挂载，无重复风险。
3. 「先查后挂」是硬规则：重复 `addSubIssue` 会产生重复子项；脚本化时按 `nodes[].number` 过滤后再发 mutation。

## 5. 验证读数（挂载后复查，2026-12-13 原始返回摘录）

```json
{"i162":{"number":162,"subIssues":{"nodes":[{"number":183,"state":"OPEN"}],"totalCount":1}},
 "i172":{"number":172,"subIssues":{"nodes":[],"totalCount":0}},
 "i183":{"number":183,"subIssues":{"nodes":[{"number":189,"state":"OPEN"},{"number":190,"state":"OPEN"},{"number":193,"state":"OPEN"},{"number":194,"state":"OPEN"}],"totalCount":4}}}
```

与 §1 归组表 100% 一致（183=4、162=1、172=0）。复算命令即 §3 第一步的查询。
