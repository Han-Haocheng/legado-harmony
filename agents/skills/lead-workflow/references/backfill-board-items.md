# 回填与状态校准（gh 命令长清单）

- 用途：lead-workflow 技能「GitHub 项目管理面」的支撑件（卡 #331）。
- 流程与判据的主源是 CONTRIBUTING.md §16/§17，本页**只放命令与现算读数**，不复述判据。
- 本页所有数字一律用本页命令现算，不把任何数字当长期事实。

## 0. 前置

```bash
cd <repo root>                                   # 任意工作树；仓库由 origin 或 --repo 解析
export XDG_CACHE_HOME=/mnt/d/Project/legado-harmony/.tmp-work/ghcache   # 本机 gh 必需
gh auth status
```

## 1. 取三个 id（现算，写死会过期）

```bash
# 1.1 project 编号与 id（PVT_...）
gh project list --owner Han-Haocheng --format json | jq -c '.projects[]|{number,title,id}'

# 1.2 Status 字段 id（PVTSSF_...）与选项 id（item-edit 必须用）
gh project field-list 3 --owner Han-Haocheng --format json \
  | jq -c '.fields[]|select(.name=="Status")|{id,name,options:[.options[]|{id,name}]}'
```

2026-12-15 现算读数（**对照用，不是常量**）：

| 项 | 值 |
| --- | --- |
| project id | PVT_kwHOAoKd7s4BvpAT（number=3，用户级 Project） |
| Status field id | PVTSSF_lAHOAoKd7s4BvpATzhtoeA8 |
| Todo 选项 | f75ad846 |
| In Progress 选项 | 47fc9ee4 |
| Done 选项 | 98236657 |

## 2. 盘点（回填前必做，防重）

```bash
# 2.1 板上已有 item 与分列计数
gh project item-list 3 --owner Han-Haocheng --limit 400 --format json \
  | jq -c '{total:(.items|length), byStatus:(.items|group_by(.status)|map({s:.[0].status,n:length}))}'

# 2.2 事实侧：open issue
gh issue list --state open --limit 400 --json number,title,labels

# 2.3 事实 vs 板（唯一入口；不要自己写第二套判定）
node scripts/dispatch.mjs state --json | jq -c '.summary'
```

判读：summary.offBoard = 事实侧有、板上没有的 open issue 数；summary.drift = 板上列与真值不一致的条数；summary.specialOnBoard = 真值无对应板列（status:user-test / status:blocked）、只披露不计漂移的条数。

## 3. 历史回填（把 issue 加进板：item-add）

```bash
# 3.1 单条（幂等：先查再插）
N=331
item=$(gh project item-list 3 --owner Han-Haocheng --limit 400 --format json \
  | jq -r --argjson n "$N" '.items[]|select(.content.number==$n)|.id')
if [ -z "$item" ]; then
  gh project item-add 3 --owner Han-Haocheng \
    --url "https://github.com/Han-Haocheng/legado-harmony/issues/$N"
else
  echo "已在板：$item"
fi

# 3.2 批量回填缺失项：先干跑看差集，再执行
mkdir -p .tmp-work
gh issue list --state open --limit 400 --json number -q '.[].number' | sort -n > .tmp-work/open-issues.txt
gh project item-list 3 --owner Han-Haocheng --limit 400 --format json \
  | jq -r '.items[]|select(.content.number)|.content.number' | sort -n > .tmp-work/board-numbers.txt
comm -23 .tmp-work/open-issues.txt .tmp-work/board-numbers.txt            # 干跑：只在事实侧、不在板上的编号

comm -23 .tmp-work/open-issues.txt .tmp-work/board-numbers.txt | while read -r n; do
  gh project item-add 3 --owner Han-Haocheng \
    --url "https://github.com/Han-Haocheng/legado-harmony/issues/$n"
done
```

注意：item-add 成功只保证进板，Status 由板侧默认值与内置 workflow 决定，**不一定**等于真值；回填完必须做 §4。

## 4. 状态校准（把列改成真值：item-edit）

```bash
# 4.1 单条（itemId 从 2.1 的 .items[].id 取；option 取 §1 的三个之一）
gh project item-edit \
  --id <itemId> \
  --project-id PVT_kwHOAoKd7s4BvpAT \
  --field-id PVTSSF_lAHOAoKd7s4BvpATzhtoeA8 \
  --single-select-option-id 47fc9ee4

# 4.2 批量：不要手写循环——让 dispatch.mjs 生成同样的命令并执行
node scripts/dispatch.mjs sync              # dry-run：逐条打印 gh project item-edit / item-add 命令
node scripts/dispatch.mjs sync --apply      # 执行（item-add 之后用返回的 item id 接着 item-edit）
```

路径优先用 4.2：真值判定、防重、add+edit 组合都在脚本里（CONTRIBUTING.md §17）；手写循环属于第二套实现（AGENTS.md §5.1）。

## 5. 复算与收口判据

```bash
node scripts/dispatch.mjs state --json | jq -c '.summary'   # 期望 drift=0 offBoard=0
node scripts/dispatch.mjs sync --apply                       # 期望「无可执行动作（零漂移）」
node scripts/dispatch.mjs plan | tail -3                     # 期望出现建议合计
node scripts/dispatch.mjs log "回填+校准收敛：drift=0 offBoard=0"
```

| 判据 | 期望 |
| --- | --- |
| state.summary.drift | 0 |
| state.summary.offBoard | 0 |
| sync --apply 输出 | 0 条待执行 |
| state.summary.specialOnBoard | status:user-test / status:blocked 只披露，不计漂移 |

## 6. 已知坑

- **drift 是单向的**：脚本只把真值写进板，不反向改 issue/PR 状态；出现「板对、事实错」要先修事实（关单、开 PR），再 sync。
- **gh 分页**：--limit 400 覆盖当前规模；再大要加 limit 或改 GraphQL 游标，否则会把已有项误判成 offBoard。
- **.tmp-work/ 不入库**：dispatch-log.md 与 gh 缓存都在本地，换机或换工作树要重建（mkdir -p .tmp-work）。
