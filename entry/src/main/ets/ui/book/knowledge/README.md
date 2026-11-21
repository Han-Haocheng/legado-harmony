# ui/book/knowledge —— 书籍知识 / 人物 / 事件（上游 ui/book/knowledge/ 4,568 行）

> 上游路径：app/src/main/java/io/legado/app/ui/book/knowledge/
> 本目录职责：一本书的「人物档案 / 剧情事件 / 知识条目」三套数据的列表、详情与关系网。

## 1. 上游结构（22 个文件，逐文件行数）

| 上游文件 | 行数 | 本端对应 | 状态 |
|---|---|---|---|
| BookKnowledgeListContract.kt | 68 | KnowledgeModels.ets | 已移植 |
| BookKnowledgeListViewModel.kt | 100 | BookKnowledgeScreens.ets | 已移植 |
| BookKnowledgeListScreen.kt | 170 | BookKnowledgeScreens.ets | 已移植 |
| BookKnowledgeDetailViewModel.kt | 208 | BookKnowledgeScreens.ets | 已移植 |
| BookKnowledgeDetailScreen.kt | 230 | BookKnowledgeScreens.ets | 已移植 |
| BookEventListContract.kt | 58 | KnowledgeModels.ets | 已移植 |
| BookEventListViewModel.kt | 98 | BookEventScreens.ets | 已移植 |
| BookEventListScreen.kt | 175 | BookEventScreens.ets | 已移植 |
| BookEventDetailViewModel.kt | 175 | BookEventScreens.ets | 已移植 |
| BookEventDetailScreen.kt | 128 | BookEventScreens.ets | 已移植 |
| BookCharacterListContract.kt | 64 | KnowledgeModels.ets | 已移植 |
| BookCharacterListViewModel.kt | 297 | BookCharacterScreens.ets | 已移植（AI 识别除外） |
| BookCharacterListScreen.kt | 422 | BookCharacterScreens.ets | 已移植（AI 识别除外） |
| BookCharacterDetailViewModel.kt | 298 | BookCharacterScreens.ets | 已移植（配音联动除外） |
| BookCharacterDetailScreen.kt | 572 | BookCharacterScreens.ets | 已移植（头像裁剪除外） |
| BookCharacterNetworkViewModel.kt | 288 | BookCharacterScreens.ets | 数据层已移植，视图简化为关系列表 |
| BookCharacterNetworkScreen.kt | 423 | BookCharacterScreens.ets | 简化为关系列表（无力导向图） |
| BookKnowledgeContract.kt | 128 | KnowledgeModels.ets | 常量/标签已移植 |
| KnowledgeSharedComponents.kt | 240 | KnowledgeSharedComponents.ets | 已移植（编辑弹窗改为内联输入） |
| CharacterAvatarImage.kt | 128 | BookCharacterScreens.ets（头像首字） | 部分：Uri 图片 + 首字占位 |
| CharacterAvatarSourceSheet.kt | 130 | 未移植（提示） | 相册/AI 生成入口，SDK 无 ActivityResult 等价物 |
| CharacterAvatarCropDialog.kt | 168 | 未移植（提示） | 图片裁剪，属平台能力波次 |

## 2. 本端文件

| 文件 | 职责 |
|---|---|
| KnowledgeModels.ets | 6 个 UiState / 条目 UI / 角色·声音·知识类型常量 / JSON（别名/标签/关键词）工具 / uuid / limit 夹取 |
| KnowledgeDataSource.ets | 数据端口（对齐上游 BookKnowledgeGateway 18 方法）+ DAO 实现（trim、limit 夹取、可空过滤语义） |
| KnowledgeSharedComponents.ets | 编辑字段、标签编辑器、chip、空态、页头 |
| BookKnowledgeScreens.ets | 知识列表 + 详情 |
| BookEventScreens.ets | 事件列表 + 详情 |
| BookCharacterScreens.ets | 人物列表 + 详情 + 关系网 |
| BookKnowledgeRouteScreen.ets | 路由宿主：tab（人物/事件/知识）× page（列表/详情/关系网） |

## 3. 数据层现状（开工前已与 Lead 对齐）

- 5 张表实体齐备：BookCharacterProfile / BookCharacterEvent / BookCharacterRelation / BookKnowledgeEntry / BookOutlineNode（对齐上游 data/entities/BookKnowledge.kt）。
- BookKnowledgeDao 18 方法 + BookKnowledgeDaoImpl（RDB）；Lead 修好了 6 个读方法的占位符/参数不匹配，并加了 AppModule.knowledge getter。
- 上游 data/repository/BookKnowledgeRepository.kt（142 行）+ domain/gateway/BookKnowledgeGateway.kt（73 行）不单开线；其语义（参数 trim + limit 夹取 + 可空过滤）已搬进 KnowledgeDataSource.ets。
- 可空过滤（characterId / maxChapterIndex / type / chapterIndex / nodeType）用 null 表示"不限"；DAO 接口这几个参数是非空类型，实现里用 as 断言把 null 传下去（类型层断言，运行期仍是 null）。data 层把参数改可空后这三处断言可删。

## 4. 与上游的差异（都在 README 记，不在代码里造假）

1. **头像**：只支持图片链接/本地路径 + 首字占位；相册选图与裁剪入口给"未移植"提示。
2. **关系网**：上游力导向图（Canvas + 拖拽 + 缩放）；本端按人物分组的**关系列表**，数据取自同一 getBookCharacterRelations。
3. **AI 识别人物**：入口保留，点击提示未移植（依赖 IdentifyBookCharactersUseCase + AiArtifact 任务流 + AI 子系统）。
4. **配音联动**：上游保存人物时会同步 BookCastStore / CastMemoryMirror / VoicePoolStore（与朗读多角色共用一份档案）。朗读 cast 子系统未移植，这里只落档案本身，不做镜像同步。
5. **编辑交互**：上游每个字段点开弹窗编辑（KnowledgeEditFieldCard）；本端改为内联输入框，字段集合一致。

## 5. 复跑 / 验证

- 逻辑冒烟（已入库）：

  ```bash
  node harmony/entry/src/main/ets/ui/book/knowledge/verify/check-knowledge-logic.mjs
  ```

  覆盖 KnowledgeModels.ets 里从上游搬来的纯函数：别名文本 <-> JSON（, ， 换行 切分、去空、去重）、
  标签/关键词 JSON 数组、toIntOrNull（空串/非数字 -> null，用于章节范围"不限"）、coerceLimit（limit 夹取）、
  CharacterRole.order（男主0 女主1 男配2 女配3 其它99）、知识类型/声音性别/声音池中文标签、uuid 形状。
  最近一次：全部通过。

- 结构自检（括号/引号平衡、导入全部被使用、无 any / Object.assign / Array.from、ForEach 都带 key、Blank 只在 Row/Column/Flex 内）：覆盖本目录 8 个 .ets，最近一次 clean。
- 探针：本机无鸿蒙 SDK（OHOS_BASE_SDK_HOME / HVIGOR_HOME 为空），交由 Lead 跑 reachability-probe。

## 6. 遗留

- 人物关系的新增/编辑（上游 BookKnowledgeContract 里有 add_character_relation 入口）本轮只读不改：写关系需要选目标人物 + 关系类型，等关系网图布局一起做。
- 大纲节点（book_outline_nodes / getOutlineNodes）已在数据端口里保留，但上游本批 UI 没有大纲页，暂不建页面。

## 7. i18n（$r）进度

- 第一批（已有资源的恒等映射）已迁移 68 条：`$r('app.string.<key>')`；文案属性统一为 `ResourceStr`
  （KnowledgeHeader.title / KnowledgeEmpty.text / KnowledgeEditField.label·placeholder / TagChip.text），
  toast 统一收 `ResourceStr` 并在内部经 `getStringSync` 转文本后再 `showToast`（不依赖 showToast 是否接受 Resource）。
- 未迁移 51 条：缺 key 的自写文案（提示/空态/占位）、参数化拼接（`已选 %d 项` 一类）、组件内拼接
  （标签编辑器的「新增 + 标题」）。资源占位符实测是 `%d`/`%s`（非位置式），第二批用
  `getStringSync(id, args)` 对齐。
- **占位按钮已删**：「AI识别人物」（识别依赖未移植的 IdentifyBookCharactersUseCase）与
  「从相册选择 / 裁剪」（本 SDK 无 ActivityResult 等价物）两个死按钮连同其 toast 一并移除，
  不再展示不可用入口；头像仍支持图片链接/本地路径 + 首字占位。
