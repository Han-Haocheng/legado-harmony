# 设备侧 A/B 检查清单（epub-fragment-cut）

用途：验证 PR #38（DOM 级 fragment 截取）在真实设备上不回归。**这是抽样回归，不是等价证明**，
不作为切片验收，也不能写进任何覆盖率数字。

## 判据口径（Lead 2026-12-01 定死，不许改）

- **主判据：`hdc shell uitest dumpLayout`** 取组件树 JSON，从 JSON 里抽正文 Text 节点的 text 属性，
  拼成文本文件后逐字 diff。它不依赖正文可选中、不依赖调试包，可机器抽取、可重复执行，
  符合 AGENTS.md §9 第 4 条「数据化处理优先于模拟触控」。
- **兜底**：仅当 dumpLayout 不可用时才用截图人工比对，且**必须在归档里标注「判据降级为目视」**。
- **禁止**：把截图当逐字证据（那会削弱「逐字」这条判据）。

## 正文抽取的节点筛选条件（写死，换人按这个抽，不要自由发挥）

取 `hdc shell uitest dumpLayout` 输出的 JSON 树，按下列条件**只保留正文节点**：

1. 节点 `attributes.type`（或 `type`）为 `Text`；
2. `attributes.text` 非空；
3. **窗口树截取**：只看 `bounds` 完全落在「页眉底以上、页脚顶以下」的节点——
   页眉下沿 = 章节标题节点的 `bounds` 下沿，页脚上沿 = 页码/进度节点的 `bounds` 上沿；
   页面长时整份 dump 很大，所以**先按这条 bounds 条件过滤，再抽 text**，不要 dump 全树后再人眼看；
4. 排除三类非正文节点（正则，正则一律用整串匹配）：
   - `^\d{1,2}:\d{2}$`（状态栏时间）
   - `^\d+\s*/\s*\d+$`（页码 x/y）
   - `^\d+%$`（电量）
5. 章节标题节点（`attributes.text` 等于导航栏标题的那一个）**不参与正文 diff**，单独记录用于步骤 7 的目录不变性核对；
6. 保序：按节点在 dump 中的先后顺序拼接，**不排序**（顺序本身是判据的一部分）。

抽取脚本建议（一次性，不入库、不入门禁）：

```bash
jq -r '.children | .. | objects | select((.attributes.type // .type) == "Text")
        | select((.attributes.text // "") != "")
        | .attributes.text' dump.json > page.txt
```
再按第 3、4 条过滤（bounds 与三条正则）。**首次执行必须自检**：抽出的文本首行应等于页面可见首段、
末行应等于页面可见末段；不一致说明筛选条件选错，停下来改条件而不是改判据。

## 前置

一台可用设备/模拟器；两本真实 epub——
**A**：正常书（有完整 NCX/nav 目录，正文未分段更）
**B**：边界书（正文里出现 `style="display:none"` 或未闭合标签，优先选触发过 fragment 截取的分章书）。
没有 B 时用 `fixtures/f4-display-none.xhtml` 的写法把某章替换成带 display:none 的段落自造。

## 步骤（按序执行，每步留证据）

1. **定型**：记下 A/B 的文件名、大小、`sha256sum`，以及 PR #38 的 commit sha。
2. **基线（改前）**：在**固定 sha `aabb509`**（PR #38 之前的集成点）上构建并安装；导入 A、B 两本。
   —— 不要用「PR #38 之前」这种会漂移的说法，就用 aabb509；构不出该 sha 就**中止本次抽样**并在
   issue 记录原因，不要拿别的提交顶替。
3. **抓 A 基线**：打开 A 的第 1、2 章，按上面的口径各 dump 一次并抽文本：
   `hdc shell uitest dumpLayout -p <bundle> -o /data/local/tmp/dump.json` →
   `hdc file recv /data/local/tmp/dump.json ./dump-A-ch1.json` → 抽成 `baseline/A-ch1.txt`、`A-ch2.txt`。
4. **抓 B 基线**：同法存 `baseline/B-ch1.txt`、`B-ch2.txt`；另记 `B.totalChapterNum` 与第一章标题
   （目录页或 dump 里的导航节点均可）。
5. **切到 PR #38**：同机同构建配置重装（记下新 sha），重复步骤 3、4，存到 `after/`。
6. **逐字比对**：`diff baseline/A-ch1.txt after/A-ch1.txt`，A 的四份全做一次（ch1/ch2 × A/B 只 diff A）。
7. **目录不变性**：A、B 的章节总数与第一章标题必须与步骤 3/4 记录**完全相同**（数字直接对照，不靠眼看）。
8. **归档**：4 份 diff 原始输出 + 两本 sha256 + 两个构建 sha（aabb509 与 PR #38 sha）+ dump 的筛选命令
   （含 bounds 与正则原文）贴回 issue。判据若降级为目视，必须写明「判据降级为目视」。

## 预期差异范围（写死，超出即判回归）

| 书 | 允许差异 | 不允许（任一出现即判回归） |
|---|---|---|
| A 正常书 | **零差异**（逐字相同） | 任何字符差异、章节数变化、图片丢失 |
| B 边界书 | 只有两类：① `display:none` 元素里的文字**消失**；② fragment 边界之外的多余文字消失/边界内文字补齐 | 排版整体错乱、章节丢失/重复、图片丢失、正文变成空白 |

## 判定

- A 四份 diff 全空 + 目录数一致 + B 只出现上表两类差异 → 抽样通过，记「设备侧抽样通过（非等价证明）」。
- A 出现任何差异 → **立即回滚 PR #38**，diff 作为回归证据贴回 issue。
- B 出现不允许的差异 → 先判是实现错还是夹具选得不对（B 本身可能有脏结构），再决定回滚或换书。
- dumpLayout 全程不可用 → 只能降级目视，且本次结果**不得**写入任何「通过」记录。
