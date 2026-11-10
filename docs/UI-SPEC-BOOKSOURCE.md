# 书源界面规格（UI-SPEC-BOOKSOURCE）

> 目标：鸿蒙端（harmony/）照搬上游 Android 书源相关前端。上游基线为本仓库当前 main 分支，
> 源码根 app/src/main/java/io/legado/app/。本文只做只读盘点，不改任何代码。
> 阅读顺序建议：§0 状态口径 → §1 界面总览 → 逐屏 §3–§8 → §9 占位能力清单 → §11 鸿蒙现状差异。

---

## 0. 状态口径

| 状态 | 判定 |
| --- | --- |
| **可做** | 鸿蒙端现有能力即可实现：ArkUI 标准控件 + 已有 book_sources 数据层 + 已有规则解析引擎（service/source/engine/）+ 已接过的 DocumentViewPicker。**不等于已实现**，只表示没有平台阻碍。 |
| **占位** | 依赖鸿蒙端尚未落地的子系统（见 §9 的 G1–G9）。控件要按上游位置渲染，但置为禁用态并给出说明文案，不静默失败。 |
| **不做** | 纯 Android 实现载体或平台专有机制，鸿蒙端不产出等价控件（清单见 §10）。 |

关于「不做」的口径说明：上游书源界面里**真正平台专有的"控件"极少**，绝大多数 Android 专有物是
"实现载体"（Room 派生视图、Intent 路由、ActivityResult 契约、Rhino 绑定、前台 Service、SAF）。
它们不是界面上看得见的控件，所以不计入控件统计，单独列在 §10，避免把"没搬 Intent"误读成"少做了界面"。

补充口径：

- 表中 S1-C01 … 是结构控件，S2-D1-C01 … 是弹层控件，S3-F01 … 是编辑页字段控件。
- "已实现"标记指鸿蒙端 view/BookSourceView.ets 当前已有的能力（详见 §11）。
- 所有占位控件都必须有可见的禁用理由文案；上游没有"点了没反应"的控件，鸿蒙端也不应出现。

### 0.1 统计

| 界面 | 结构控件 | 可做 | 占位 | 不做 | 字段控件 |
| --- | --- | --- | --- | --- | --- |
| S1 书源管理入口 | 6 | 2 | 3 | 1 | — |
| S2 书源列表页（含 6 个弹层） | 97 | 89 | 8 | 0 | — |
| S3 书源编辑页 | 30 | 23 | 7 | 0 | 69（全可做） |
| S4 书源调试页 | 20 | 18 | 2 | 0 | — |
| S5 搜索页（含 4 个弹层） | 45 | 29 | 16 | 0 | — |
| S6 导入导出 | 21 | 17 | 4 | 0 | — |
| **合计** | **219** | **178** | **40** | **1** | **69** |

字段控件并入合计后：**288 个控件 = 可做 247 / 占位 40 / 不做 1**。

> 占位 40 个的分布：网络/在线链路 27（其中搜索页独占 16）、批量校验 4、登录与 Cookie 3、
> 剪贴板与分享 4、扫码 2。占比最大的前置是 §9 的 G1（网络抓取层），它单独卡住 27 个控件；
> 换句话说**先补网络层，占位就从 40 掉到 13**，这是性价比最高的一步。

---

## 1. 界面总览

| 编号 | 界面 | 上游实现 | 鸿蒙现状 |
| --- | --- | --- | --- |
| S1 | 书源管理入口（入口矩阵，非独立屏） | ui/main/my/MyScreen.kt、ui/main/MainNavGraph.kt、ui/book/search/ScopeSelectSheet.kt、ui/widget/components/changeSource/ChangeSourceSheet.kt | 我的页/设置页尚未搬，入口需随宿主页一起做 |
| S2 | 书源列表页 | ui/book/source/manage/（Screen/Contract/ViewModel/Sort + CheckSourceBottomSheet） | **部分已实现**（列表+导入+开关+删除+3 段筛选） |
| S3 | 书源编辑页 | ui/book/source/edit/（Screen/Route/Contract/ViewModel） | 未实现 |
| S4 | 书源调试页 | ui/book/source/debug/ + model/Debug.kt | 未实现 |
| S5 | 搜索页（搜索主页 + 结果 + 范围/设置弹层） | ui/book/search/（SearchScreen/ScopeSelectSheet/SearchSourceSection） | 未实现（阅读器内的本地搜索是另一套） |
| S6 | 导入导出 | 列表页内弹层 + widget/components/importComponents/ + filePicker/FilePickerSheet.kt | **导入部分已实现**（仅本地 JSON 文件） |

导航键（上游 Navigation 3，供对照）：MainRouteBookSourceManage / MainRouteBookSourceEdit(sourceUrl?) /
MainRouteBookSourceDebug(sourceUrl?)（ui/main/MainNavKey.kt:51-68，路由常量 :372-379，注册在
ui/main/MainNavGraph.kt:424-510）。鸿蒙端不要照搬这三个"路由键"，用本端页面栈即可；但**参数形状要对齐**：
列表页是 importUrl: String?，编辑页是 sourceUrl: String?（null = 新建），调试页是 sourceUrl: String?。

---

## 2. 全局容器（先照搬这三层，逐屏不再重复）

上游三个书源相关页面共用同一套容器，顺序固定，鸿蒙端应先落这套容器再填内容：

1. **列表页容器** ListScaffold（ui/widget/components/list/ListScaffold.kt:45-148）
   结构 = AppScaffold( DynamicTopAppBar + 内容 + SelectionBottomBar + FAB + SnackbarHost )。
2. **顶栏** DynamicTopAppBar（ui/widget/components/topbar/DynamicTopAppBar.kt:33-148）
   三种形态：普通（返回+标题+副标题+搜索+topBarActions+更多）、搜索展开（标题下方插入 SearchBar）、
   选择态（返回键变 X、标题变"已选 n/总数"、actions 区整块收起）。
3. **选择底栏** SelectionBottomBar（ui/widget/components/SelectionBottomBar.kt:70）
   顺序：全选 → 反选 → 主操作（删除，红）→ 更多（次要操作菜单）。

书源页特有的一条约定：RuleListScaffold（ui/widget/components/rules/RuleListScaffold.kt:40-116）
把"删除主操作 + 删除确认对话框"固定下来，所以 S2 的删除确认只有一处（列表页与分组页共用同一文案）。

鸿蒙端映射建议：Column { 顶栏 Builder + 内容 List }；禁用态用 .enabled(false).opacity(0.5)
加 accessibilityText 说明，不引入 Material/Glass 那套滚动行为（鸿蒙无等价物，属外观细节，不阻塞）。

---

## 3. S1 书源管理入口

**入口路径**（上游全部 6 条，已用 grep 全仓确认，无第 7 条）：

1. **我的页 → 规则区 → 书源管理**（ui/main/my/MyScreen.kt:157-167；事件 PrefClickEvent.OpenBookSourceManage，
   ui/main/my/MyViewModel.kt:31；宿主分发 ui/main/MainScreen.kt:694-703）—— 主入口。
2. **搜索页 → 范围弹层 → 左上「书源管理」**（ui/book/search/ScopeSelectSheet.kt:92-100，
   回调 onConfirm 接到 SearchScreen.kt:665-687 的 SearchIntent.OpenSourceManage）。
3. **换源弹层 → 更多菜单 → 「书源管理」**（ui/widget/components/changeSource/ChangeSourceSheet.kt:289-299，
   走 MainActivity.createBookSourceManageIntent 重启宿主）。
4. **外部 Intent 直达**（ui/main/MainIntent.kt:117-127，可带 importSource 预填导入；
   路由解析 ui/main/MainNavigator.kt:537-543）。
5. **规则订阅 / 书源 URL 导入回调 → 列表页并自动拉起导入**（ui/main/MainNavGraph.kt:1427-1430）。
6. **WebView 内「导入书源」回调 → 列表页 importUrl**（ui/main/MainNavGraph.kt:396-402）。

| ID | 控件 | 状态 | 动作 / 占位原因 | 上游 |
| --- | --- | --- | --- | --- |
| S1-C01 | 我的页「书源管理」条目（图标 + 标题 + 描述「创建/导入/编辑/管理书源」） | 可做 | 点击进 S2 列表页；鸿蒙无已有宿主页，随「我的」页一起补 | MyScreen.kt:157-167 |
| S1-C02 | 搜索页范围弹层左上「书源管理」按钮 | 可做 | 进 S2；依赖 S5 范围弹层先落地 | ScopeSelectSheet.kt:92-100 |
| S1-C03 | 换源弹层更多菜单「书源管理」 | 占位 | 换源弹层本身依赖在线书源（G1/G8），整块未搬；入口随换源一起做 | ChangeSourceSheet.kt:289-299 |
| S1-C04 | 外部 Intent 直达（含 importSource 预填） | 不做 | Android Intent + 路由常量机制；鸿蒙端如需外部导入，按 want/uri 单独设计，不照搬 extras 语义 | MainIntent.kt:117-127 |
| S1-C05 | 规则订阅页「导入书源」 | 占位 | 需网络拉取书源 URL（G1）；规则订阅页亦未搬 | MainNavGraph.kt:1427-1430 |
| S1-C06 | WebView 内「导入书源」 | 占位 | 需 ArkWeb（G3）+ 网络（G1） | MainNavGraph.kt:396-402 |

> 旁证：首页模块（homepageModules 字段）有独立的「浏览源模块」页（ui/main/homepage/manage/BrowseSourcesPage.kt），
> 它读书源表但不属于书源管理链路，本规格不含。

---

## 4. S2 书源列表页

**入口**：S1 的 C01 / C02；以及编辑页返回后回落到此。
**上游结构**：BookSourceRouteScreen（manage/BookSourceScreen.kt:89-151，负责 effect/ActivityResult 粘合）+
BookSourceScreen（:153-746，纯 UI）。状态见 manage/BookSourceContract.kt:17-127。

布局顺序（自上而下）：顶栏 → 搜索框（展开态）→ 列表（可选域名分组标题）→ 底部选择工具栏（多选时）→ FAB（无选中时）→ Snackbar。

### 4.1 顶栏与菜单

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S2-C01 | 返回 | 可做 | 退出列表页；选择态时变成「×」= 退出多选 | BookSourceScreen.kt:439；DynamicTopAppBar.kt:85-93 |
| S2-C02 | 标题「书源」／选择态「已选 n/总数」 | 可做 | 选择态自动改文案 | DynamicTopAppBar.kt:73-81 |
| S2-C03 | 副标题 = 当前分组筛选名（默认「全部」） | 可做 | 随筛选变化 | BookSourceScreen.kt:437 |
| S2-C04 | 搜索图标 | 可做 | 展开/收起顶栏搜索框 | DynamicTopAppBar.kt:98-104 |
| S2-C05 | 搜索框（占位符「搜索书源」）+ 清除 | 可做 | 按名称/URL/分组过滤（VM 的 filterFor） | DynamicTopAppBar.kt:126-146；BookSourceViewModel.kt:132 |
| S2-C06 | 「筛选」图标 | 可做 | 打开分组筛选弹层（4.5） | BookSourceScreen.kt:451-457 |
| S2-C07 | 「更多」按钮 | 可做 | 打开下列菜单 | DynamicTopAppBar.kt:108-122 |
| S2-C08 | 菜单·分组管理 | 可做 | 打开分组管理弹层（4.6） | BookSourceScreen.kt:534-536 |
| S2-C09 | 菜单·本地导入 | 可做 | 拉系统文件选择（json / text），读文本后进导入流程（§8） | :537-547 |
| S2-C10 | 菜单·二维码导入 | 占位 | 需扫码 + 相机权限（G4） | :548-550 |
| S2-C11 | 菜单·网络导入 | 可做 | 打开「网络导入」弹层（§8 S6-C03）；其中 URL 拉取分支占位（G1） | :551-553 |
| S2-C12 | 菜单·按域名分组（可勾选态） | 可做 | 切换列表按二级域名分组并插分组标题行 | :554-559 |
| S2-C13 | 菜单·手动排序 | 可做 | 排序=Default，配合拖动排序 | :561 |
| S2-C14 | 菜单·智能排序（权重） | 可做 | 按 weight 排序 | :562 |
| S2-C15 | 菜单·按名称 | 可做 | 按 bookSourceName | :563 |
| S2-C16 | 菜单·按 URL | 可做 | 按 bookSourceUrl | :564 |
| S2-C17 | 菜单·按最后更新时间 | 可做 | 按 lastUpdateTime | :565-571 |
| S2-C18 | 菜单·按响应时间 | 可做 | 按 respondTime | :572-578 |
| S2-C19 | 菜单·按启用状态 | 可做 | 按 enabled 分组 | :579 |
| S2-C20 | 菜单·降序（可勾选态） | 可做 | 翻转 sortAscending | :580-585 |
| S2-C21 | FAB「+」新建 | 可做 | 进 S3 编辑页（sourceUrl = null）；有选中时隐藏 | :459；ListScaffold.kt:70-82 |

### 4.2 列表区

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S2-C22 | 快速滚动条（右侧拖动条） | 可做 | 长列表拖动定位；ArkUI 用 List.scrollBar 或自绘近似 | BookSourceScreen.kt:589；lazylist/LazyList.kt:60-88 |
| S2-C23 | 域名分组标题行（按域名分组时插入） | 可做 | 只读标题；域名取二级域名，取不到归 # | BookSourceScreen.kt:599-611；BookSourceViewModel.kt:170 |
| S2-C24 | 行·复选框（仅多选态出现） | 可做 | 显示选中；行整体点击即切换 | SelectionItemCard.kt:160-183 |
| S2-C25 | 行·源名 | 可做 | 单行省略；**已实现** | BookSourceScreen.kt:657 |
| S2-C26 | 行·分组文本（第二行） | 可做 | 单行省略；**已实现** | :670-677 |
| S2-C27 | 行·校验消息（checkMessage） | 占位 | 消息来自批量校验结果（G7），未校验恒为空；占位时整行不渲染（上游也是 null 即隐藏） | :678-683；BookSourceViewModel.kt:224 |
| S2-C28 | 行·发现状态圆点（有发现 URL 才显示：绿=发现已启用 / 红=待启用） | 可做 | 纯装饰，状态文案由无障碍描述承担 | :666-668、831-843 |
| S2-C29 | 行·启用开关 | 可做 | 直接写库（setEnabled）；**已实现** | :695-702 |
| S2-C30 | 行尾·「编辑」按钮 | 可做 | 进 S3 编辑页 | :704-709 |
| S2-C31 | 行尾·「更多」按钮 | 可做 | 打开行内菜单（4.3） | :710-728 |
| S2-C32 | 行·点击 | 可做 | **点击 = 切换选中（进入多选），不是进详情**；上游没有单独的详情页 | :694；SelectionItemCard.kt:93-94 |
| S2-C33 | 行·长按 = 拖动排序 | 可做 | 仅"手动排序且未按域名分组"时可用；拖起有触感反馈，松手提交 customOrder | :613、189-210、639-656；SelectionItemCard.kt:329-344 |

### 4.3 行菜单（BookSourceItemMenu，BookSourceScreen.kt:848-904）

顺序：置顶 → 置底（条件）→ 登录（条件）→ 搜索 → 调试 → 删除 → 启用/禁用发现（条件）。

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S2-C34 | 行菜单·置顶 | 可做 | 同条件才出现；置 customOrder 到边界 | :870-877 |
| S2-C35 | 行菜单·置底 | 可做 | 同上 | :874-877 |
| S2-C36 | 行菜单·登录（仅 loginUrl 非空） | 占位 | 需 ArkWeb 登录页（G3）+ 登录态 Cookie 存储（G9） | :878-882 |
| S2-C37 | 行菜单·搜索 | 占位 | 进 S5 并限定本源；在线检索依赖 G1/G8 | :883-885 |
| S2-C38 | 行菜单·调试 | 占位 | 进 S4；调试运行依赖 G1/G2 | :886-888 |
| S2-C39 | 行菜单·删除 | 可做 | 打开删除确认（4.8）；**已实现**（鸿蒙现走长按/左滑） | :889-891 |
| S2-C40 | 行菜单·启用/禁用发现（仅 exploreUrl 非空） | 可做 | 写 enabledExplore | :892-901 |

### 4.4 选择态（底部工具栏）

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S2-C41 | 取消选择（顶栏 ×） | 可做 | 清空选中 | BookSourceScreen.kt:443 |
| S2-C42 | 全选 | 可做 | 选中当前"可见列表"（含过滤后） | :444-446 |
| S2-C43 | 反选 | 可做 | 可见列表取反 | :447-450 |
| S2-C44 | 删除（主操作，红） | 可做 | 打开删除确认 | RuleListScaffold.kt:107-111 |
| S2-C45 | 启用所选 | 可做 | 批量 enabled = true | :461-468 |
| S2-C46 | 禁用所选 | 可做 | 批量 enabled = false | :469-476 |
| S2-C47 | 启用发现 | 可做 | 批量 enabledExplore = true | :477-484 |
| S2-C48 | 禁用发现 | 可做 | 批量 enabledExplore = false | :485-492 |
| S2-C49 | 加入分组 | 可做 | 打开分组名输入弹层（4.8），把分组并入现有分组串 | :493；TextListInputDialog |
| S2-C50 | 移出分组 | 可做 | 同上，从分组串移除 | :494 |
| S2-C51 | 置顶 | 可做 | 批量挪到列表头 | :495-502 |
| S2-C52 | 置底 | 可做 | 批量挪到列表尾 | :503-510 |
| S2-C53 | 区间校验（选中区间内全选） | 可做 | 纯选择逻辑：取最小/最大下标之间的所有项 | :511-517；BookSourceViewModel.kt:452-457 |
| S2-C54 | 校验书源 | 占位 | 打开校验弹层（4.7）后需后台校验服务（G7）+ 网络（G1） | :518-523 |
| S2-C55 | 导出 | 可做 | 打开导出弹层（§8 S6-C17） | :524-527 |
| S2-C56 | 左侧拖选手柄（多选时批量框选） | 可做 | 竖向拖动按行累积选中；ArkUI 用 PanGesture + 命中行计算 | :733-743；components/DraggableSelectionHandler.kt:21-70 |
| S2-C57 | 校验进度 Snackbar（含「取消」） | 占位 | 进度来自校验服务（G7）；文案「源名 进度 x/y」 | :212-223；BookSourceViewModel.kt:229-234 |
| S2-C58 | 结果 Snackbar（导入成功/失败、导出成功/失败、已复制上传 URL） | 可做 | 底部提示；其中「复制 URL」动作依赖剪贴板（G5）→ 该动作占位 | :109-136；BookSourceViewModel.kt:599-656 |

### 4.5 弹层：分组筛选（BookSourceGroupFilterSheet，BookSourceScreen.kt:920-1040）

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S2-D1-C01 | 弹层标题「分组」 | 可做 | 只读 | :954 |
| S2-D1-C02 | 分组搜索框 | 可做 | 按分组名过滤（不区分大小写） | :957-962 |
| S2-D1-C03 | 分区标题「默认分组」 | 可做 | 只读 | :970-973 |
| S2-D1-C04 | 「全部」 | 可做 | 清除筛选 | :929 |
| S2-D1-C05 | 「已启用」 | 可做 | 过滤 enabled = true | :930 |
| S2-D1-C06 | 「未启用」 | 可做 | 过滤 enabled = false | :931 |
| S2-D1-C07 | 「需要登录」 | 可做 | 过滤 loginUrl 非空 | :932 |
| S2-D1-C08 | 「未分组」 | 可做 | 过滤分组串为空 | :933 |
| S2-D1-C09 | 「已启用发现」 | 可做 | 过滤 enabledExplore 且 exploreUrl 非空 | :934 |
| S2-D1-C10 | 「未启用发现」 | 可做 | 过滤 !enabledExplore | :935 |
| S2-D1-C11 | 分区标题「其他分组」 | 可做 | 只读 | :979-983 |
| S2-D1-C12 | 用户分组项（2 列网格、单选） | 可做 | 点选即筛选并关闭弹层；当前项高亮 | :984-986、1005-1040 |

### 4.6 弹层：分组管理（GroupManageBottomSheet，ui/widget/components/GroupManageBottomSheet.kt:52-356）

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S2-D2-C01 | 标题「分组管理」／多选态「已选 n」 | 可做 | 选择态切换文案 | :118-122 |
| S2-D2-C02 | 分组行（分组名） | 可做 | 非多选态点击展开/收起重命名区 | :279-294 |
| S2-D2-C03 | 行·「编辑」图标 | 可做 | 展开重命名输入区 | :305-310 |
| S2-D2-C04 | 重命名输入框 + 「确定」 | 可做 | 提交后把所有含该分组的源改写（updateGroup） | :322-352；BookSourceViewModel.kt:388-397 |
| S2-D2-C05 | 行·「删除」图标 | 可做 | 二次确认后清空分组（不删源） | :311-317 |
| S2-D2-C06 | 行长按进入多选 + 复选框 | 可做 | 进入多选态并选中该行 | :290-302 |
| S2-D2-C07 | 全选／取消全选 | 可做 | 切换全部分组选中 | :220-233 |
| S2-D2-C08 | 删除所选（含数量）＋确认框 | 可做 | 批量清空这些分组 | :236-248；BookSourceViewModel.kt:398-414 |

### 4.7 弹层：校验（执行 / 配置）

**执行弹层** CheckBookSourceSheet（BookSourceScreen.kt:785-824）：

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S2-D3-C01 | 弹层标题「校验书源」 | 可做 | 只读 | :798 |
| S2-D3-C02 | 关键词输入框（默认「我的」/源配置的 checkKeyWord） | 可做 | 单行文本，提交时 trim | :814-822 |
| S2-D3-C03 | 左上「设置」按钮 | 可做 | 切到配置弹层 | :799-805 |
| S2-D3-C04 | 右上「开始校验」 | 占位 | 需校验服务（G7）+ 网络（G1）+ JS（G2）；占位时置灰并提示「校验需在线抓取能力，当前版本未接入」 | :806-812 |

**配置弹层** CheckSourceBottomSheet（manage/CheckSourceBottomSheet.kt:22-115）：

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S2-D4-C01 | 校验超时滑块（0–300 秒，默认 180） | 可做 | 拖动改超时，松手落库（checkSettingsGateway） | :52-58 |
| S2-D4-C02 | 勾选「搜索」 | 可做 | 与「发现」互斥联动（两者至少留一个） | :67-71 |
| S2-D4-C03 | 勾选「发现」 | 可做 | 同上 | :73-77 |
| S2-D4-C04 | 勾选「书籍信息」 | 可做 | 取消时连带取消目录/正文 | :81-85 |
| S2-D4-C05 | 勾选「目录」 | 可做 | 依赖「信息」勾选（未勾则禁用）；取消连带取消正文 | :88-93 |
| S2-D4-C06 | 勾选「正文」 | 可做 | 依赖「目录」勾选（未勾则禁用） | :96-101 |
| S2-D4-C07 | 确定 | 可做 | 保存配置并切回执行弹层 | :104-112 |
| S2-D4-C08 | 取消 | 可做 | 丢弃草稿并切回执行弹层 | 同上 |

### 4.8 其他弹层

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S2-D5-C01 | 删除确认框（标题「删除」+「确定删除？」） | 可做 | 复用于单条删除与批量删除 | BookSourceScreen.kt:425-433；RuleListScaffold.kt:75-87 |
| S2-D5-C02 | 确认（删除选中项） | 可做 | 删源并清空选择 | :431 |
| S2-D5-C03 | 取消 | 可做 | 关弹层 | :432-433 |
| S2-D6-C01 | 分组名输入弹层标题（「加入分组」/「移出分组」） | 可做 | 同一控件两种文案 | :401-416 |
| S2-D6-C02 | 分组名输入框 + 已有分组 chip（点选回填） | 可做 | 单行文本；chip 来自 state.groups | 同上；importComponents/ImportComponents.kt:58-106 同构 |
| S2-D6-C03 | 确定 | 可做 | 提交加入/移出 | :407 / :415 |
| S2-D6-C04 | 取消 | 可做 | 关弹层 | :406 / :413 |

---

## 5. S3 书源编辑页

**入口**：S2 行内「编辑」（S2-C30）、S2 FAB（新建）、S4 返回、以及阅读页/详情页/视频页的"编辑书源"回调
（ui/book/read/ReadBookRouteScreen.kt:173,346、ui/book/manga/MangaReaderRouteScreen.kt:64,163、
ui/book/video/VideoPlayerScreen.kt:173,212、ui/book/info/BookInfoRouteScreen.kt:63,179；
注册处 MainNavGraph.kt:444-472）。

**上游结构**：BookSourceEditRoute（edit/BookSourceEditRoute.kt:24-83，副作用 + 丢弃确认）+
BookSourceEditScreen（:61-191，顶栏 + 6 Tab 的 HorizontalPager + 每 Tab 一个 LazyColumn）。
状态 edit/BookSourceEditContract.kt:11-97；字段表 edit/BookSourceEditViewModel.kt:323-408。

布局顺序：顶栏（返回 + 标题 + 调试 + 更多）→ Tab 行（6 个）→ 可左右滑的字段列表 → FAB（保存）。
基本信息 Tab 的第一屏是"选项卡片区"（类型/启用/发现 + Cookie/事件监听/自定义按钮），其余是字段卡片。

### 5.1 顶栏、菜单、Tab

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S3-C01 | 返回 | 可做 | 有改动 → 弹「退出且不保存？」（S3-C26）；无改动直接回 | BookSourceEditScreen.kt:93-99；:67-69 |
| S3-C02 | 标题「编辑书源」 | 可做 | 只读 | :91 |
| S3-C03 | 顶栏「调试」图标 | 占位 | = 保存并调试 → S4；调试运行依赖 G1/G2 | :101-105 |
| S3-C04 | 顶栏「更多」按钮 | 可做 | 打开下列菜单 | :106-111 |
| S3-C05 | 菜单·登录 | 占位 | = 保存并登录（G3/G9） | :383-385 |
| S3-C06 | 菜单·搜索 | 占位 | = 保存并跳搜索（G1/G8） | :386-388 |
| S3-C07 | 菜单·Cookie | 占位 | 清除本源 cookie（G9 Cookie 存储未搬） | :389-391 |
| S3-C08 | 菜单·自动补全（可勾选态） | 可做 | 保存时按 bookList 反推补全 name/author/kind/wordCount/lastChapter/intro/coverUrl/bookUrl；逻辑是纯字符串（上游 help/RuleComplete.kt 88 行），可移植 | :392-395；ViewModel:186-207 |
| S3-C09 | 菜单·复制书源 | 占位 | 整源 JSON 写剪贴板（G5） | :396-398 |
| S3-C10 | 菜单·粘贴书源 | 占位 | 从剪贴板读文本并解析（G5）；解析本身可做（见 §8 S6-C03） | :399-401 |
| S3-C11 | 菜单·设置源变量 | 可做 | 先保存再打开源变量编辑弹层（S3-C27） | :402-404 |
| S3-C12 | 菜单·分享 | 占位 | 整源 JSON 走系统分享（G6） | :405-407 |
| S3-C13 | 菜单·日志 | 可做 | 打开应用日志弹层（AppLogSheet） | :408-410 |
| S3-C14 | 菜单·帮助 | 可做 | 打开 ruleHelp.md 的 Markdown 弹层；需把 app/src/main/assets/web/help/md/ 搬到 rawfile/ | :411-413；ViewModel:123-129 |
| S3-C15 | Tab 行（基本信息 / 搜索 / 发现 / 详情 / 目录 / 正文） | 可做 | 点选切页，与滑动双向同步 | :114-121；Contract:11-18 |
| S3-C16 | 左右滑动切 Tab | 可做 | 滑动落定后同步选中态 | :76-85、132-136 |
| S3-C17 | 保存 FAB | 可做 | 校验 url/name 非空 → 写库 → 回列表；改名时按"新 URL 插入 + 旧 URL 删除"处理 | :124-130；ViewModel:209-244 |
| S3-C18 | 字段卡片（标题 + 值预览 4 行 + 点击） | 可做 | 点击打开字段编辑弹层 | :193-218 |
| S3-C19 | 字段编辑弹层（多行文本 4–24 行） | 可做 | 逐字符回写草稿；空串 = 删除该键 | :220-252；ViewModel:422-431 |
| S3-C20 | 选项卡片·类型（下拉：文本/音频/图片/文件/视频） | 可做 | 选后写 bookSourceType（0–4） | :263-284；arrays.xml 的 book_type |
| S3-C21 | 选项卡片·启用 | 可做 | 写 enabled | :285-290 |
| S3-C22 | 选项卡片·发现 | 可做 | 写 enabledExplore | :291-296 |
| S3-C23 | 选项卡片·自动保存 Cookie | 可做 | 写 enabledCookieJar（开关本身不需要 Cookie 存储） | :298-304 |
| S3-C24 | 选项卡片·事件监听 | 可做 | 写 eventListener | :305-310 |
| S3-C25 | 选项卡片·自定义按钮 | 可做 | 写 customButton | :311-316 |
| S3-C26 | 丢弃确认对话框（退出／是／否） | 可做 | 「是」= 丢弃回列表；「否」= 留在编辑页 | BookSourceEditRoute.kt:71-82 |
| S3-C27 | 源变量编辑弹层（标题 + 说明 + 多行文本 + 保存） | 可做 | 读写"源变量"；鸿蒙端落 KV（如 preferences） | ViewModel:246-276；Contract:53 |
| S3-C28 | 保存失败提示（URL/名称不能为空） | 可做 | Toast/Snackbar | ViewModel:214-216 |
| S3-C29 | 日志弹层 | 可做 | 只读滚动列表 | AppLogSheet |
| S3-C30 | 帮助 Markdown 弹层 | 可做 | 只读 Markdown 渲染 | MarkdownSheet |

> 上游没有"独立详情页"：列表行点击是选择，不是进详情；"看一个书源"就是打开编辑页。

### 5.2 字段清单（6 个 Tab，共 69 个字段控件）

控件统一为「只读卡片 + 点击弹出多行文本编辑」，因此全部是可做。
标 ⚠JS = 字段能编辑，但运行时依赖 JS 沙箱（G2）才有意义，鸿蒙端应在字段旁标注「当前版本不生效」。

**基本信息（13）** — BookSourceEditViewModel.kt:326-340

| ID | 字段 | 文案 | 状态 | 上游 |
| --- | --- | --- | --- | --- |
| S3-F01 | bookSourceUrl | 书源 URL | 可做 | BookSource.kt:36 |
| S3-F02 | bookSourceName | 书源名称 | 可做 | :38 |
| S3-F03 | bookSourceGroup | 分组 | 可做 | :40 |
| S3-F04 | bookSourceComment | 注释 | 可做 | :73 |
| S3-F05 | loginUrl | 登录地址 ⚠JS | 可做 | :65 |
| S3-F06 | loginUi | 登录 UI ⚠JS | 可做 | :67 |
| S3-F07 | loginCheckJs | 登录检测 JS ⚠JS | 可做 | :69 |
| S3-F08 | coverDecodeJs | 封面解密 JS ⚠JS | 可做 | :71 |
| S3-F09 | bookUrlPattern | 详情页 URL 正则 | 可做 | :45 |
| S3-F10 | header | 请求头 ⚠JS | 可做 | :63 |
| S3-F11 | variableComment | 变量说明 | 可做 | :75 |
| S3-F12 | concurrentRate | 并发率 | 可做 | :61 |
| S3-F13 | jsLib | jsLib（无本地化文案，直接显示键名）⚠JS | 可做 | :56 |

**搜索（11）** — BookSourceEditViewModel.kt:341-353

| ID | 字段 | 文案 | 状态 | 上游 |
| --- | --- | --- | --- | --- |
| S3-F14 | searchUrl | 搜索 URL | 可做 | BookSource.kt:89 |
| S3-F15 | ruleSearch.checkKeyWord | 校验关键字 | 可做 | SearchRule.kt:14 |
| S3-F16 | ruleSearch.bookList | 书籍列表 | 可做 | :15 |
| S3-F17 | ruleSearch.name | 书名 | 可做 | :16 |
| S3-F18 | ruleSearch.author | 作者 | 可做 | :17 |
| S3-F19 | ruleSearch.kind | 分类 | 可做 | :19 |
| S3-F20 | ruleSearch.wordCount | 字数 | 可做 | :24 |
| S3-F21 | ruleSearch.lastChapter | 最新章节 | 可做 | :20 |
| S3-F22 | ruleSearch.intro | 简介 | 可做 | :18 |
| S3-F23 | ruleSearch.coverUrl | 封面 URL | 可做 | :23 |
| S3-F24 | ruleSearch.bookUrl | 详情页 URL | 可做 | :22 |

**发现（12）** — BookSourceEditViewModel.kt:354-367

| ID | 字段 | 文案 | 状态 | 上游 |
| --- | --- | --- | --- | --- |
| S3-F25 | exploreUrl | 发现 URL | 可做 | BookSource.kt:83 |
| S3-F26 | ruleExplore.bookList | 书籍列表 | 可做 | ExploreRule.kt:13 |
| S3-F27 | ruleExplore.name | 书名 | 可做 | :14 |
| S3-F28 | ruleExplore.author | 作者 | 可做 | :15 |
| S3-F29 | ruleExplore.kind | 分类 | 可做 | :17 |
| S3-F30 | ruleExplore.wordCount | 字数 | 可做 | :22 |
| S3-F31 | ruleExplore.lastChapter | 最新章节 | 可做 | :18 |
| S3-F32 | ruleExplore.intro | 简介 | 可做 | :16 |
| S3-F33 | ruleExplore.coverUrl | 封面 URL | 可做 | :21 |
| S3-F34 | ruleExplore.bookUrl | 详情页 URL | 可做 | :20 |
| S3-F35 | ruleExplore.pageParam | 翻页参数名 | 可做 | :24 |
| S3-F36 | homepageModules | 首页模块（JSON） | 可做 | BookSource.kt:105 |

> 注意：上游把 homepageModules 放在「发现」Tab，并且**没有**「首页」Tab——
> R.string.source_tab_homepage 是遗留文案，Compose 版未使用。鸿蒙端照此，不新增首页 Tab。

**详情（12）** — BookSourceEditViewModel.kt:368-381

| ID | 字段 | 文案 | 状态 | 上游 |
| --- | --- | --- | --- | --- |
| S3-F37 | ruleBookInfo.init | 详情页初始化 | 可做 | BookInfoRule.kt:13 |
| S3-F38 | ruleBookInfo.name | 书名 | 可做 | :14 |
| S3-F39 | ruleBookInfo.author | 作者 | 可做 | :15 |
| S3-F40 | ruleBookInfo.kind | 分类 | 可做 | :17 |
| S3-F41 | ruleBookInfo.wordCount | 字数 | 可做 | :22 |
| S3-F42 | ruleBookInfo.lastChapter | 最新章节 | 可做 | :18 |
| S3-F43 | ruleBookInfo.intro | 简介 | 可做 | :16 |
| S3-F44 | ruleBookInfo.coverUrl | 封面 URL | 可做 | :20 |
| S3-F45 | ruleBookInfo.tocUrl | 目录页 URL | 可做 | :21 |
| S3-F46 | ruleBookInfo.canReName | 可重命名 | 可做 | :23 |
| S3-F47 | ruleBookInfo.downloadUrls | 下载地址规则 | 可做 | :24 |
| S3-F48 | ruleBookInfo.relatedBooks | 相关书籍 | 可做 | :25 |

**目录（10）** — BookSourceEditViewModel.kt:382-393

| ID | 字段 | 文案 | 状态 | 上游 |
| --- | --- | --- | --- | --- |
| S3-F49 | ruleToc.preUpdateJs | 更新前置 JS ⚠JS | 可做 | TocRule.kt:10 |
| S3-F50 | ruleToc.chapterList | 目录列表 | 可做 | :11 |
| S3-F51 | ruleToc.chapterName | 章节名称 | 可做 | :12 |
| S3-F52 | ruleToc.chapterUrl | 章节 URL | 可做 | :13 |
| S3-F53 | ruleToc.formatJs | 格式化 JS ⚠JS | 可做 | :14 |
| S3-F54 | ruleToc.isVolume | 是否卷 | 可做 | :15 |
| S3-F55 | ruleToc.updateTime | 章节信息 | 可做 | :18 |
| S3-F56 | ruleToc.isVip | 是否 VIP | 可做 | :16 |
| S3-F57 | ruleToc.isPay | 是否购买 | 可做 | :17 |
| S3-F58 | ruleToc.nextTocUrl | 下一页目录 URL | 可做 | :19 |

**正文（11）** — BookSourceEditViewModel.kt:394-406

| ID | 字段 | 文案 | 状态 | 上游 |
| --- | --- | --- | --- | --- |
| S3-F59 | ruleContent.content | 正文 | 可做 | ContentRule.kt:13 |
| S3-F60 | ruleContent.subContent | 副文内容 | 可做 | :14 |
| S3-F61 | ruleContent.title | 章节名称（正文内取） | 可做 | :15 |
| S3-F62 | ruleContent.nextContentUrl | 下一页正文 | 可做 | :16 |
| S3-F63 | ruleContent.webJs | 网页 JS ⚠JS | 可做 | :17 |
| S3-F64 | ruleContent.sourceRegex | 源码正则 | 可做 | :18 |
| S3-F65 | ruleContent.replaceRegex | 替换正则 | 可做 | :19 |
| S3-F66 | ruleContent.imageStyle | 图片样式 | 可做 | :20 |
| S3-F67 | ruleContent.imageDecode | 图片解密 JS ⚠JS | 可做 | :21 |
| S3-F68 | ruleContent.payAction | 购买操作 ⚠JS | 可做 | :22 |
| S3-F69 | ruleContent.callBackJs | callBackJs ⚠JS | 可做 | :24 |

**上游编辑页里不可编辑的字段**（照搬时不要"顺手补全"，否则与上游行为不一致）：
exploreScreen（发现筛选，BookSource.kt:85）、ruleReview（段评，:99，且上游 TypeConverter 直接把 ReviewRule
序列化成 null，:327-331）、以及排序/统计类 customOrder / weight / respondTime / lastUpdateTime
（由列表排序与校验写入，不是用户手填）。

---

## 6. S4 书源调试页

**入口**：S2 行内菜单「调试」（S2-C38）、S3 顶栏调试图标（S3-C03，保存后进）。
**上游结构**：BookSourceDebugScreen（debug/BookSourceDebugScreen.kt:47-316），
事件模型 model/Debug.kt（EventKind 定义 :400-407；码与阶段对应 :56-62），
状态机 debug/BookSourceDebugContract.kt:9-52，运行 debug/BookSourceDebugViewModel.kt:79-142。

布局顺序：顶栏（返回 + 标题 + 清空）→ 控制卡片（源名 + 目标 chip 行 + 输入框 + 示例 chip 行）→ 过滤 chip 行 → 日志条目列表 → FAB（开始/停止）。

| ID | 控件 | 状态 | 动作 / 占位原因 | 上游 |
| --- | --- | --- | --- | --- |
| S4-C01 | 返回 | 可做 | 退出并停止调试 | :53、74 |
| S4-C02 | 标题「调试」 | 可做 | 只读 | :73 |
| S4-C03 | 顶栏「清空日志」 | 可做 | 清空 entries（纯本地） | :76-81 |
| S4-C04 | FAB 开始/停止 | 占位 | 启动调试需网络抓取（G1）+ 规则执行（部分规则需 JS，G2）；占位态禁用并提示「调试需在线抓取能力」 | :85-96；VM:79-108 |
| S4-C05 | 源名显示 | 可做 | 只读 | :169-173 |
| S4-C06 | 目标 chip·搜索 | 可做 | 切目标，输入框 label 变「搜索关键字」 | :174-182；:294-309 |
| S4-C07 | 目标 chip·发现 | 可做 | label「发现 URL」 | 同上 |
| S4-C08 | 目标 chip·详情 | 可做 | label「详情页 URL」 | 同上 |
| S4-C09 | 目标 chip·目录 | 可做 | label「目录页 URL」 | 同上 |
| S4-C10 | 目标 chip·正文 | 可做 | label「正文页 URL」 | 同上 |
| S4-C11 | 调试输入框（多行，最多 4 行） | 可做 | 文本输入；加载中禁用 | :183-190 |
| S4-C12 | 示例 chip 行（校验关键字 + 「系统」+ 各发现分类） | 占位 | 发现分类来自解析 exploreUrl（需抓取，G1）；搜索类示例来源 checkKeyWord 可做但整行统一置灰更一致 | :191-201；VM:59-68 |
| S4-C13 | 过滤 chip·全部 | 可做 | 重置过滤 | :113-121；:310-315 |
| S4-C14 | 过滤 chip·过程 | 可做 | 只留 Message/Completed | 同上 |
| S4-C15 | 过滤 chip·响应 | 可做 | 只留 4 类 Source 事件 | 同上 |
| S4-C16 | 过滤 chip·错误 | 可做 | 只留 Error | 同上 |
| S4-C17 | 日志条目卡片（类型标题 + 相对耗时 + 消息 4 行 + 时间戳） | 可做 | 只读；4 类响应用主色、错误用错误色、完成用第三色 | :219-281 |
| S4-C18 | 条目详情 Markdown 弹层（原始响应全文） | 可做 | 点条目打开；内容为空时显示空态 | :142-148 |
| S4-C19 | 空态提示（「等待调试日志…」/「输入内容并开始调试」） | 可做 | 按运行状态切换文案 | :123-132 |
| S4-C20 | 运行中自动滚到底 | 可做 | 新条目到达时滚到末项 | :64-68 |

**占位的实际形态**：整页可以完整搭出来并在"无网络"下静态可用（切目标、填关键词、看空态、清空），
但"开始"不可用。这样比整页隐藏更符合"照搬 + 占位"的要求。

---

## 7. S5 搜索页

**入口**（上游 5 条，已 grep 确认）：

1. 主界面搜索按钮（手机端 FAB MainScreen.kt:351-362；宽屏侧栏 :444-450）。
2. 阅读记录页点"不在书架的书" → 带关键词进搜索（MainNavGraph.kt:1438-1447）。
3. 书籍详情/阅读页内的"搜索"（MainNavGraph.kt:1522-1524）。
4. 书源列表行菜单「搜索」（S2-C37，带书源范围）。
5. 编辑页菜单「搜索」（S3-C06，带书源范围）。

**上游结构**：SearchScreen（search/SearchScreen.kt:144-834），范围弹层 search/ScopeSelectSheet.kt:34-240，
范围编码 search/SearchScope.kt:16-178，按源分组区 search/SearchSourceSection.kt:39-117，
结果项 ui/widget/components/book/SearchBookItem.kt。

布局顺序：顶栏（返回 + 标题 + 设置 + 精确搜索 + 范围）→ 搜索框 → 未提交时"提示面板"（书架命中 + 搜索历史）
/ 已提交时"结果区"（按源分组 or 列表）+ 顶部浮动计数卡 + 加载更多 footer → FAB（开始/停止/加载更多）。

### 7.1 顶栏与输入

| ID | 控件 | 状态 | 动作 / 占位原因 | 上游 |
| --- | --- | --- | --- | --- |
| S5-C01 | 返回 | 可做 | 退出搜索（会暂停引擎） | :307-309 |
| S5-C02 | 标题「搜索」 | 可做 | 只读 | :320 |
| S5-C03 | 「设置」图标（有范围时高亮） | 可做 | 打开搜索设置弹层（7.5） | :328-339 |
| S5-C04 | 「精确搜索」切换 | 可做 | 切换 MatchMode（精确/默认） | :340-350 |
| S5-C05 | 「筛选/范围」图标 | 可做 | 打开范围弹层（7.4） | :351-362 |
| S5-C06 | 搜索框（占位符「搜索关键字」） | 可做 | 输入防抖 200ms 自动更新查询词 | :373-392；:190-201 |
| S5-C07 | 提交搜索（键盘搜索键/搜索按钮） | 占位 | 真正检索需在线书源调度 + 网络（G1/G8） | :295-305 |
| S5-C08 | 清除输入 | 可做 | 清空查询词 | :378-390 |
| S5-C09 | FAB 开始／停止／加载更多 | 占位 | 同 C07；未搜索时不显示 | :395-410 |

### 7.2 未提交提示面板（SearchSuggestionPanel，:960-1064）

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S5-C10 | 「书架」命中区标题 | 可做 | 只读 | :981-991 |
| S5-C11 | 书架命中条目（书名 + 作者） | 可做 | 点击直接打开书架里的书（本地数据，无需网络） | :993-1000 |
| S5-C12 | 「搜索历史」标题 + 「清空全部」按钮 | 可做 | 打开清空确认框（S5-C44） | :1003-1029 |
| S5-C13 | 历史条目 | 可做 | 点击回填输入框（回填后发起搜索仍占位，见 C07） | :1048-1061 |
| S5-C14 | 历史条目·删除 | 可做 | 单条删除 | :1053-1059 |
| S5-C15 | 空历史提示 | 可做 | 只读 | :1031-1046 |

### 7.3 结果区与结果项

| ID | 控件 | 状态 | 动作 / 占位原因 | 上游 |
| --- | --- | --- | --- | --- |
| S5-C16 | 顶部浮动计数卡（「共 n 条」+「已处理 x/y 源」） | 占位 | 计数来自在线搜索进度（G8） | :595-624 |
| S5-C17 | 列表布局（SearchBookListItem 竖排） | 占位 | 无在线结果可渲染；行结构见下方"结果项字段" | :534-591 |
| S5-C18 | 按源分组布局（SearchSourceSection） | 占位 | 同上 | :479-532 |
| S5-C19 | 源分组标题行（源名 + 数量徽标 + 「查看全部」） | 占位 | 「查看全部」打开按源展开弹层（S5-C31） | SearchSourceSection.kt:54-83 |
| S5-C20 | 源分组横向卡片（SearchBookGridItem：封面 + 书名 2 行） | 占位 | 同上 | SearchSourceSection.kt:86-115；SearchBookItem.kt:265-378 |
| S5-C21 | 结果项·封面（在架 ✓ / 同名同作者 ↺ 角标；被质量检测排除时模糊 + 蒙版） | 占位 | 封面加载依赖网络（G1） | SearchBookItem.kt:109-174 |
| S5-C22 | 结果项·书名 + 多来源数量徽标 | 占位 | 同上 | :183-206 |
| S5-C23 | 结果项·作者 + 「最新: 章节名」 | 占位 | 同上 | :208-232 |
| S5-C24 | 结果项·简介（固定 2 行） | 占位 | 同上 | :234-246 |
| S5-C25 | 结果项·分类/字数标签（横滑） | 占位 | 同上 | :248-263 |
| S5-C26 | 结果项点击 → 书籍详情 | 可做 | 导航到已有 BookInfoView（有结果后即可用） | :556-567 |
| S5-C27 | 结果项长按 → 预览弹层 | 可做 | 打开 SearchBookPreviewSheet（详情 / 加入书架） | :568-571；:785-797 |
| S5-C28 | 预览弹层·「查看详情」/「加入书架」 | 可做 | 加入书架走本地库 | :790-796 |
| S5-C29 | 加载更多 footer（搜索中 / 无结果 / 有更多 / 到底） | 占位 | 依赖在线分页（G8） | :1066-1115 |
| S5-C30 | 滚到底自动加载更多 | 占位 | 同上 | :173-215 |
| S5-C31 | 按源展开弹层（某源全部结果 + 加载更多 + 空态/错误） | 占位 | 同上 | :1123-1213 |

### 7.4 范围选择弹层（ScopeSelectSheet，ScopeSelectSheet.kt:34-240）

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S5-C32 | 弹层标题「选择分组」 | 可做 | 只读 | :47、:91 |
| S5-C33 | 过滤搜索框（占位符「筛选」） | 可做 | 过滤分组名/源名/源分组/源 URL | :116-121；:77-86 |
| S5-C34 | 「全部书源」项 | 可做 | 选中 = 不限范围 | :125-140 |
| S5-C35 | Tab「分组 / 书源」 | 可做 | 切换两个列表；打开时按当前范围决定初始 Tab | :144-151；:51 |
| S5-C36 | 分组多选列表 | 可做 | 勾选分组（选中后清空源级选择） | :154-184 |
| S5-C37 | 书源多选列表（源名 + 分组副标题） | 可做 | 勾选单源（选中后清空分组选择） | :185-229 |
| S5-C38 | 左上「书源管理」 | 可做 | 进 S2（= S1-C02） | :92-100 |
| S5-C39 | 右上「确定」 | 可做 | 提交草稿选择并关闭 | :101-112 |
| S5-C40 | 空列表提示 | 可做 | 无匹配源时显示 | :186-196 |

### 7.5 搜索设置弹层（SearchScreen.kt:689-771）

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S5-C41 | 布局模式下拉（按源分组 / 列表） | 可做 | 切换结果区布局 | :697-711 |
| S5-C42 | 「内容质量检测」入口 | 占位 | 需抓正文 + 清洗（G1）+ 内容处理链路 | :713-718 |
| S5-C43 | 搜索类型：全部 / 文本 / 漫画 / 音频 / 视频 | 可做 | 多选，过滤参与搜索的源类型 | :720-767 |

### 7.6 其他弹层

| ID | 控件 | 状态 | 动作 / 说明 | 上游 |
| --- | --- | --- | --- | --- |
| S5-C44 | 清空搜索历史确认框 | 可做 | 确认后清空本地历史 | :631-644 |
| S5-C45 | 空范围纠偏框（关闭精确搜索 / 改搜全部源） | 可做 | 两个动作二选一 | :646-663 |

---

## 8. S6 导入导出

**入口**：S2 更多菜单（本地 / 二维码 / 网络导入）、S2 选择态「导出」（S2-C55）、S1-C05/C06 的 importUrl 预填。
**上游结构**：列表页内联的 BatchImportDialog / SourceInputDialog / FilePickerSheet
（ui/widget/components/importComponents/ImportComponents.kt:58-268、filePicker/FilePickerSheet.kt:22-78），
流程在 BookSourceViewModel.kt:459-657。

### 8.1 导入（4 条路径）

| ID | 控件 | 状态 | 动作 / 占位原因 | 上游 |
| --- | --- | --- | --- | --- |
| S6-C01 | 本地文件导入（系统文件选择，json / text/plain / text/*） | 可做 | 选文件 → 读文本 → 进批量导入弹层；**已实现**（鸿蒙用 DocumentViewPicker，上限 16MB 防呆） | BookSourceScreen.kt:224-231；ViewModel:472-476 |
| S6-C02 | 二维码导入（拉起扫码） | 占位 | 需扫码能力 + 相机权限（G4） | :232-235、548-550 |
| S6-C03 | 网络导入弹层（多行输入「URL 或 JSON」+ 确定/取消 + 历史 chip） | 可做 | 粘贴 JSON 走本地解析；URL 分支见 C04（置灰/提示） | ImportComponents.kt:58-106；BookSourceScreen.kt:254-258 |
| S6-C04 | 从 URL 拉取书源（含 #requestWithoutUA 后缀、sourceUrls 批量清单） | 占位 | 需网络层（G1） | ViewModel:463-471、509-537 |
| S6-C05 | 批量导入弹层三态（加载中 / 错误 / 成功列表） | 可做 | 加载中转圈、错误弹窗显示原因、成功进列表 | ImportComponents.kt:126-157 |
| S6-C06 | 全选 / 取消全选 | 可做 | 切换全部条目勾选 | :196-206 |
| S6-C07 | 更多菜单·按状态筛选（「只选新增」/「只选更新」） | 可做 | 按 ImportStatus 批量勾选 | BookSourceScreen.kt:286-292；ViewModel:561-568 |
| S6-C08 | 项·「保留原名」 | 可做 | 导入时沿用旧源名称；落 importKeepName 偏好 | :293-300；ViewModel:544-559 |
| S6-C09 | 项·「保留分组」 | 可做 | 同上（importKeepGroup） | :301-308 |
| S6-C10 | 项·「保留启用状态」 | 可做 | 同上（importKeepEnable，同时保留 customOrder） | :309-316；ViewModel:578-583 |
| S6-C11 | 菜单·「自定义分组」 | 可做 | 打开 C12 | :317-319 |
| S6-C12 | 自定义分组对话框（分组名输入 + 「追加到现有分组」开关） | 可做 | 确认后写导入选项 | :327-336；:748-783 |
| S6-C13 | 条目行（源名 + URL + 状态徽标 + 勾选） | 可做 | 点击切换勾选 | ImportComponents.kt:244-255、347-389 |
| S6-C14 | 条目「编辑」→ JSON 字段列表（布尔=开关，其余=文本框） | 可做 | 就地改该条目的字段后再导入 | :223-229、272-345 |
| S6-C15 | 「导入」按钮（写入勾选条目） | 可做 | 写库（新增/覆盖）；**已实现**（鸿蒙 BookSourceImport 已给新增/更新/跳过/失败计数） | :208-221；ViewModel:570-605 |
| S6-C16 | 导入结果提示 | 可做 | Snackbar/Toast 文案「导入完成」；**已实现**（鸿蒙是 4 计数 toast） | ViewModel:599-603 |

### 8.2 导出（2 条路径）

| ID | 控件 | 状态 | 动作 / 占位原因 | 上游 |
| --- | --- | --- | --- | --- |
| S6-C17 | 导出弹层（「系统目录」/「上传直链」两项） | 可做 | 两个分支入口 | BookSourceScreen.kt:240-253；FilePickerSheet.kt:38-77 |
| S6-C18 | 系统目录导出（文件名 bookSource.json，写 JSON 数组） | 可做 | 系统保存面板 → 写 GSON.toJson(选中项)；鸿蒙用 DocumentViewPicker.save | :236-239；ViewModel:607-629 |
| S6-C19 | 上传直链（第三方直链上传服务） | 占位 | 需网络（G1）+ 直链上传服务（上游 DirectLinkUpload）；鸿蒙端策略未定，先占位 | ViewModel:631-657 |
| S6-C20 | 导出成功提示 | 可做 | 「导出成功」Snackbar | ViewModel:613-618 |
| S6-C21 | 提示上的「复制 URL」动作 | 占位 | 剪贴板（G5） | :640-646；BookSourceScreen.kt:128-133 |

---

## 9. 占位所需能力（G1–G9）

| 编号 | 缺失能力 | 证据 | 影响控件 |
| --- | --- | --- | --- |
| **G1** | 网络抓取层（HTTP 客户端 / 请求-响应管线 / Cookie Jar / 编码嗅探） | 鸿蒙 ets 全仓无 createHttp、fetch、rcp 命中；书源表与规则引擎都在，唯独没有出网能力 | S1-C05、S1-C06、S2-C11(URL 分支)、S2-C37、S2-C38、S3-C03、S3-C06、S4-C04、S4-C12、S5-C07、S5-C09、S5-C16 ～ S5-C21、S5-C29 ～ S5-C31、S5-C34、S6-C04、S6-C19 |
| **G2** | JS 沙箱（@js: 与 <js> 规则执行） | service/source/engine/AnalyzeRule.ets:108 只识别不执行；service/ContentProcessor.ets:296-299、380-382 显式抛「@js: 替换需要 Rhino」 | S2-C38、S3-C03、S4-C04；以及 §5.2 标 ⚠JS 的 13 个字段（字段本身可编辑，运行时无效） |
| **G3** | ArkWeb 登录页 + 登录态（SourceLogin 未搬） | 鸿蒙 ets 无 @kit.ArkWeb、WebviewController 命中 | S1-C06、S2-C36、S3-C05 |
| **G4** | 扫码 / 相机（@kit.ScanKit 或 customScan） | 无 scanBarcode、scanCore 调用 | S2-C10、S6-C02 |
| **G5** | 剪贴板（@kit.BasicServicesKit 的 pasteboard） | 无 pasteboard 调用 | S2-C58(复制动作)、S3-C09、S3-C10、S6-C21 |
| **G6** | 系统分享（@kit.BasicServicesKit 的 systemShare） | 无 systemShare 调用 | S3-C12 |
| **G7** | 后台校验任务（上游是 BookSourceCheckService 前台服务 + 通知） | service/BookSourceCheckService.kt:28-105（NotificationCompat + startForegroundServiceCompat）；鸿蒙端无后台任务/通知封装 | S2-C27、S2-C54、S2-C57、S2-D3-C04 |
| **G8** | 在线搜索调度（多源并发搜索、分页、进度回传、结果去重合并） | 鸿蒙现有 service/BookSearchService.ets 是**书内正文搜索**，与在线书源搜索无关 | S2-C37、S3-C06、S5-C07、S5-C09、S5-C16 ～ S5-C20、S5-C29 ～ S5-C31 |
| **G9** | Cookie / 登录态存储（上游 CookieStore + CacheManager） | 无等价实现；SourceConfig.removeSource 亦未搬 | S2-C36、S3-C05、S3-C07 |

**占位建议统一形态**（避免散落实现）：

- 按钮类：.enabled(false) + 降透明，点击不响应但 accessibilityText 带上原因。
- 菜单类：菜单项渲染为禁用项，文案后缀「（暂不支持）」—— 与上游菜单顺序一致，用户能看出"这里有东西，只是现在不能用"。
- 入口类（S1-C03/C05/C06）：整条入口保留在列表里，点击弹一句"该入口依赖在线抓取能力，当前版本未接入"。
- 整块能力缺失（S4 运行、S5 结果区）：控件照常渲染，首次点击给出一次性的说明提示，不反复打断。

---

## 10. 不搬的上游实现载体（§0 的"不做"细则）

这些在界面上看不见，或属于 Android 平台机制。鸿蒙端**不产出等价控件**，用本端机制替代。控件统计里不计入，
只有 S1-C04 是"入口本身属 Android 机制"所以计入 1 个不做。

| 上游载体 | 位置 | 为什么不搬 / 鸿蒙替代 |
| --- | --- | --- |
| Room @DatabaseView 派生视图 book_sources_part | data/entities/BookSourcePart.kt:10-16 | 鸿蒙直接用 book_sources 列投影 + 内存过滤；hasLoginUrl 与 hasExploreUrl 由 loginUrl、exploreUrl 非空现算 |
| @TypeConverter 把规则对象塞成 JSON 列 | data/entities/BookSource.kt:285-333 | 鸿蒙 model/BookSource.ets 已用 JSON 列 + 手写 parse/toJson，语义等价，不搬 Room 机制 |
| Intent 路由 + EXTRA_START_ROUTE + ActivityResult 契约 | ui/main/MainIntent.kt:100-140、ui/qrcode/QrCodeResult.kt | 鸿蒙用页面栈 + 参数对象；扫码若要接，用 ScanKit 的页面式调用而非契约类 |
| Rhino @JavascriptInterface 绑定（source / java / cookie / cache） | data/entities/BaseSource.kt:83-97,231-259、help/rhino/NativeBaseSource.kt | 无等价 JS 绑定层；若引入 JS 沙箱（G2），在沙箱侧另设桥接，不照搬注解模型 |
| 前台 Service + 通知栏校验进度 | service/BookSourceCheckService.kt:28-105 | 若做校验，用鸿蒙后台任务 + 页面内进度条；**不搬通知栏进度**（属 Android 通知栈细节） |
| OkHttp / Cronet 传输栈、Jsoup 版本约束 | help/http/、AGENTS.md「不将 jsoup 升级到 1.16.2 以上」 | 鸿蒙端无此依赖；解析走 service/source/engine/（自有 Dom/Jsoup 实现） |
| 启动器别名 Activity（Launcher0 … LauncherW）与深链 | ui/main/MainActivity.kt | 鸿蒙无多入口别名概念，桌面快捷方式另议 |
| Android 无障碍 semantics（Role / selected / heading） | 各 Screen 的 Modifier.semantics | 用 ArkUI accessibilityText、accessibilityLevel、accessibilityGroup 表达同一信息（语义要求不变，API 不同） |

---

## 11. 与鸿蒙现状的差异（view/BookSourceView.ets，474 行）

现状已有：顶栏（返回 / 书源 / 导入）、三段筛选（全部 / 已启用 / 未启用，带计数）、列表行（源名 + 分组 + 类型徽标 + 开关）、
左滑删除、长按删除、空态、底部统计、本地 JSON 导入（DocumentViewPicker → service/BookSourceImport，回 4 计数）。

照搬本规格需要补的（按性价比排序，全部落在"可做"）：

| 差距 | 对应控件 | 说明 |
| --- | --- | --- |
| 无搜索 | S2-C04/C05 | 顶栏搜索框 + 过滤（名称/URL/分组） |
| 无排序（只有 3 段筛选） | S2-C06 ～ S2-C20 | 排序菜单 7 项 + 升降序 + 按域名分组 + 分组筛选弹层 |
| 无多选与批量 | S2-C24、C32、C41 ～ C56 | 多选态 + 底部工具栏 + 10 个批量动作 + 拖动排序 |
| 无编辑页 | S3 全部 | 最大一块：6 Tab + 69 字段 + 选项区（数据层已就绪） |
| 无导出 | S6-C17/C18/C20 | 导出 JSON 文件 |
| 无网络导入弹层 | S6-C03 | 可先只支持粘贴 JSON |
| 分组管理缺失 | S2-D2 | 分组重命名/删除/批量删除 |
| 行内操作缺失 | S2-C30/C31/C34/C35/C40 | 编辑、更多菜单、置顶/置底、启用发现 |
| 无障碍描述较弱 | 多处 | 上游每行 contentDescription 拼了源名/域名/分组/启用态/发现态/校验消息/拖动提示（BookSourceScreen.kt:630-638），鸿蒙现只有简版 |

数据层缺口（都属"补方法"，不是平台阻碍）：

- BookSourceRepository 现只有 queryAll / queryEnabled / getByUrl / upsert / delete / setEnabled
  （data/BookSourceRepository.ets:10-31），需补：queryGroups（去重分组名）、
  queryByGroup 或 queryByFilter（或统一为"取全量 + 内存过滤"）、批量 setEnabled(ids, v)、
  批量 setExploreEnabled(ids, v)、updateGroup(old,new) 与 removeGroup(ids,g) 与 addGroup(ids,g)、
  deleteMany(ids)、updateCustomOrder(list)。
- 需要移植两个纯函数：二级域名提取（对应上游 NetworkUtils.getSubDomainOrNull，用于按域名分组）
  与 RuleComplete.autoComplete（88 行，用于"自动补全"开关）。
- 排序语义建议照上游 BookSourceViewModel.kt:641-700 的 sortFor、filterFor、reorderBookSources 逐条对齐，
  尤其是"手动排序 + 升序"下 customOrder 的重新编号规则，否则拖动排序会出现顺序漂移。

---

## 12. 上游源码索引

| 主题 | 文件:行 |
| --- | --- |
| 书源实体（33 个持久化字段） | data/entities/BookSource.kt:33-106 |
| 规则 JSON 列转换 | data/entities/BookSource.kt:285-333 |
| 列表用派生视图 | data/entities/BookSourcePart.kt:10-40 |
| 分组串操作（加/移/去失效组） | BookSource.kt:186-244 |
| 规则子实体 | SearchRule.kt:12-24、ExploreRule.kt:12-24、BookInfoRule.kt:12-25、TocRule.kt:9-19、ContentRule.kt:12-24、ReviewRule.kt:9-21 |
| 列表页 Route / Screen | ui/book/source/manage/BookSourceScreen.kt:89-151 / :153-746 |
| 列表页 State / Intent / Effect | manage/BookSourceContract.kt:17-127 |
| 列表页 VM（筛选/排序/分组/导入/导出） | manage/BookSourceViewModel.kt:56-659 |
| 排序枚举 | manage/BookSourceSort.kt:3-5 |
| 校验配置弹层 | manage/CheckSourceBottomSheet.kt:22-115 |
| 编辑页 Screen / Route | ui/book/source/edit/BookSourceEditScreen.kt:61-415 / BookSourceEditRoute.kt:24-83 |
| 编辑页字段表（69 项） | edit/BookSourceEditViewModel.kt:323-408 |
| 编辑页保存与自动补全 | edit/BookSourceEditViewModel.kt:186-244 |
| 调试页 Screen / Contract / VM | debug/BookSourceDebugScreen.kt:47-316 / BookSourceDebugContract.kt:9-56 / BookSourceDebugViewModel.kt:21-151 |
| 调试事件模型 | model/Debug.kt:56-62,400-407 |
| 搜索页 | ui/book/search/SearchScreen.kt:144-1213 |
| 搜索范围弹层 / 编码 | search/ScopeSelectSheet.kt:34-240 / search/SearchScope.kt:16-178 |
| 按源分组区 | search/SearchSourceSection.kt:39-117 |
| 搜索结果项（列表 / 网格） | ui/widget/components/book/SearchBookItem.kt:68-263 / :265-378 |
| 列表容器 / 顶栏 / 选择底栏 | ui/widget/components/list/ListScaffold.kt:45-148、topbar/DynamicTopAppBar.kt:33-148、SelectionBottomBar.kt:70 |
| 可拖动可选中行 | ui/widget/components/card/SelectionItemCard.kt:59-131,293-376 |
| 拖选选择手柄 | ui/widget/components/DraggableSelectionHandler.kt:21-70 |
| 导入弹层 / 批量导入 / JSON 编辑 | ui/widget/components/importComponents/ImportComponents.kt:58-106,112-268,272-389 |
| 文件选择与导出选项弹层 | ui/widget/components/filePicker/FilePickerSheet.kt:22-78 |
| 分组管理弹层 | ui/widget/components/GroupManageBottomSheet.kt:52-356 |
| 导航键与入口注册 | ui/main/MainNavKey.kt:51-68,372-379、ui/main/MainNavGraph.kt:424-510 |
| 我的页入口 | ui/main/my/MyScreen.kt:157-167、ui/main/my/MyViewModel.kt:31、ui/main/MainScreen.kt:694-703 |

---

## 13. 复核用清单

| 段落 | 编号 | 行数 |
| --- | --- | --- |
| S1 | S1-C01 … S1-C06 | 6 |
| S2 | S2-C01 … S2-C58 加 S2-D1-C01 … C12 加 S2-D2-C01 … C08 加 S2-D3-C01 … C04 加 S2-D4-C01 … C08 加 S2-D5-C01 … C03 加 S2-D6-C01 … C04 | 97 |
| S3 | S3-C01 … S3-C30 | 30 |
| S3 字段 | S3-F01 … S3-F69 | 69 |
| S4 | S4-C01 … S4-C20 | 20 |
| S5 | S5-C01 … S5-C45 | 45 |
| S6 | S6-C01 … S6-C21 | 21 |
