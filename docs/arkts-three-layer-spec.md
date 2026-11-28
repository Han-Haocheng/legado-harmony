# ArkTS 移植：三层划分规范

> 定于 2026-11-21。取代此前「全量逐行翻译」的口径。
> 背景：上游 UI 212,923 行中，功能侧（Contract+ViewModel）只占 21.7%，视图侧 78.3%。
> 全量逐行翻译视图侧是浪费——176 个 ArkTS 三方库 + 我们自建的 61 个 widget 已覆盖大部分。

## 0. 一句话

**功能侧逐行 1:1，视图侧用组件重建，渲染核心逐行 1:1。**

---

## 1. 三层定义与判据

### 第一层：功能侧 —— 严格 1:1

**范围**：`*Contract.kt`、`*ViewModel.kt`、`domain/usecase/*`、`domain/model/*`、`data/repository/*`、`data/dao/*`

**判据**：这个文件定义「状态是什么」「动作有哪些」「数据从哪来」

**要求**：
- 类名、字段名、方法名、枚举值 **逐字对齐上游**
- Intent/Effect 的密封类层次与参数 **逐字对齐**
- 调用顺序 **逐条对齐**
- 可以不同：内部实现（Flow→回调、协程→async）、日志、错误处理细节

**为什么严格**：只有名字对齐，上游改动能查到我们哪里受影响。

### 第二层：视图侧 —— 用组件重建

**范围**：`*Screen.kt`、`*Content.kt`、`ui/**/components/*`、`ui/**/widget/*`、`ui/**/sheet/*`、`ui/**/dialog/*`

**判据**：这个文件「摆组件」，不「算像素」

**要求**：
- **不要求**与上游逐行对应
- **必须**按「功能点清单」逐项实现（见 §3）
- **优先**用已有组件：
  - 我们的 `ui/widget/`（61 个导出 struct）
  - 176 个 ArkTS 三方库（`CPF-ApplicationTPC`）
- 视觉一致性按「间距/圆角/密度」对照，不按代码对照

**禁止**：为了「更好看」改变上游的交互语义。

### 第三层：渲染核心 —— 逐行 1:1

**范围**：画像素、算位置、处理手势、动画时序的代码

**判据**：这个文件「画东西」或「算几何」

**要求**：
- **逐行翻译**，和上游可 diff
- **必须有 golden 测试**（参考 `harmony/testdata/reader-pagination/` 的做法：镜像 + 漂移检查 + golden 比对）
- **禁止**用组件重建

**已有样本**：`feature/reader/core/ReaderPaginator.ets`（1,639 行，逐行转写 `ReaderPaginator.kt`，golden 62/62）

---

## 2. 怎么判断一个文件属于哪层

按顺序问三个问题：

```
Q1: 这个文件里有「画像素」或「算位置」的代码吗？
    有 → 第三层（渲染核心），逐行翻译 + golden

Q2: 这个文件定义「状态/动作/数据」吗？
    有 → 第一层（功能侧），严格 1:1

Q3: 其余 → 第二层（视图侧），用组件重建
```

**拿不准时**：归到第三层（最保守）。

---

## 3. 功能点清单（视图侧的验收标准）

### 开工前必须产出

从上游 Screen 抽出功能点，写进该模块的 `PORTING.md`：

```markdown
## 功能点清单（来自 ReadBookScreen.kt）

- [ ] 翻页：点击左右区域
- [ ] 翻页：滑动
- [ ] 翻页：音量键
- [ ] 目录跳转
- [ ] 字号调整
- [ ] 行距调整
- [ ] 边距调整
- [ ] 主题切换
- [ ] 书签
- [ ] 笔记/划线
- [ ] TTS 朗读
- [ ] 亮度调节
- [ ] 全屏切换
```

### 验收

**按勾选算完成度，不按行数算。**

每个功能点必须能「点出来 / 看出来」，否则不算完成。

---

## 4. 映射表（保住可追溯）

每个模块的 `PORTING.md` 里维护：

```markdown
## 文件映射

| 上游 | 我们 | 层 | 状态 |
|---|---|---|---|
| `ui/book/read/ReadBookScreen.kt` | `ui/book/read/ReadBookScreen.ets` | 2 | 🔄 |
| `ui/book/read/ReadBookViewModel.kt` | `ui/book/read/ReadBookViewModel.ets` | 1 | ✅ |
| `ui/book/read/ReadBookContract.kt` | `ui/book/read/ReadBookContract.ets` | 1 | ✅ |
| `ui/book/read/ReaderMenu.kt` | `ui/book/read/menu/*.ets`（3 文件） | 2 | 🔄 |
| `feature/reader/core/ReaderPaginator.kt` | `feature/reader/core/ReaderPaginator.ets` | 3 | ✅ |
```

**允许「一对多」和「多对一」**，但必须写清楚。

---

## 5. 偏差登记（known-deviations）

### 两类偏差必须登记

**A. 故意不复制上游 bug**

```markdown
- materialVersion 的 displayEntries(5) vs entryValues(2) → 上游 IndexOutOfBounds
  我们只列 2 个有效选项。理由：崩溃不可用。
```

**B. 照抄了上游 bug**

```markdown
- toNumChapter 丢弃中间段 → 照抄（用户明确要求：即便上游有问题也复刻）
```

### 位置

`harmony/docs/known-deviations.md`（全局一份，按模块分节）。

> 该文件尚未建立：登记第一条真实偏差时创建（2026-11-28 核实）。上文 A/B 两段只示范记录写法，
> 不代表已发生这两条偏差。

---

## 6. 收益估算

| 部分 | 上游行数 | 策略 | 预计 | 省 |
|---|---|---|---|---|
| 功能侧 | 46,242 | 1:1 | 46,242 | 0% |
| Screen | 52,826 | 组件重建 | ~30,000 | 43% |
| 组件/弹层 | 110,605 | 176 库 + 61 widget | ~25,000 | 77% |
| **合计** | **212,923** | | **~101,000** | **53%** |

**阅读器更极端**：44,735 行里功能侧只有 5,059 行（11.3%），其余 88.7% 是视图组合。

---

## 7. 与 KMP/CMP 路线的关系

**本规范独立于路线选择。**

- 如果继续 ArkTS：本规范直接适用
- 如果转 KMP/CMP：第一层（功能侧）可能直接编译上游 Kotlin，第二层（视图侧）用 CMP，第三层（渲染核心）仍要移植

**两条路在第三层上工作量相同**——渲染核心无论如何都要写。
