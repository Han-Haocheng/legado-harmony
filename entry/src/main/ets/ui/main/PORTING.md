# ui/main 接线检查清单（PORTING）

> 目的：把「路由接线对不对」变成可复述的检查，而不是靠记忆。
> 来源：2026-11-21 集成复核一次抓到 3 个「接了等于没接」的错误（知识页 onBack 没传、
> 阅读记录点书只 back、upstreamOwnerOf 留了已实现路由的陈旧项）——三者都被下面的第 2、4 条命中。
> 上游对照文件：`app/src/main/java/io/legado/app/ui/main/MainNavGraph.kt`（entryProvider）、`MainNavKey.kt`（data class）。

## 新增 / 修改一条路由时必查

1. **参数类字段 vs 上游 route data class**
   - 本端 `*Param`（MainNavKey.ets）逐字段对照上游 `MainRouteXxx`：一个不漏、不多。
   - 上游里属于 Android Activity 请求簿记的字段（`inBookshelf`/`chapterChanged`/`openRequestId`/
     `sharedCoverKey` 之类）如果本端页面不消费，要么按页面契约裁剪，要么在参数类注释里写明理由 ——
     不要留永远读不到的死字段。
   - 反向也要查：本端页面声明了入参而上游没有（例如 `ReadBookParam.chapterIndex`），必须在注释里标「鸿蒙侧补充」。

2. **每个 @Prop 回调是否真的传了**
   - `@Component` 的回调属性有默认空实现（`= () => {}`），**不传也不报错，编译完全绿**。
     这是本清单存在的主要原因：逐条比对「页面声明了哪些回调」与「graph 传了哪些回调」。
   - 做法：打开目标 RouteScreen/Screen，把所有 `on[A-Z][A-Za-z]*:` 属性抄成一列，再对 graph 的分支逐行打勾。
   - 反例：`ROUTE_BOOK_KNOWLEDGE` 分支漏了 `onBack` → 页面返回按钮点了没反应。

3. **目标页声明的入参是否全部满足**
   - `@Prop theme/bookUrl/chapterIndex` 这类数据入参有没有传、默认值是否会静默掩盖问题
     （例如 `chapterIndex = -1` 表示「按进度」，漏传时表现是「总是跳第一章」，很容易当成上游行为）。
   - 需要 AppStorage 的（`readTheme`）确认宿主层确实有 `@StorageProp` 或已在 `pages/Index.ets` 注册。

4. **upstreamOwnerOf 里的占位项是否还成立**
   - 路由一旦真正接上页面，就把它从 `upstreamOwnerOf` 删掉，否则留下不可达代码，
     下一次读代码的人会以为它还是占位。
   - 新增占位项时写清上游归属（Activity/Screen 全路径），不要写「TODO」。

## 已验证的接线速查（2026-11-21，agent-4）

| 路由 | 上游 | 入口 | 状态 |
| --- | --- | --- | --- |
| ROUTE_BOOK_KNOWLEDGE | `MainRouteBookKnowledgeList` | 书籍详情菜单「书籍知识」 | 已接 |
| ROUTE_READ_RECORD | `MainRouteReadRecord` | 我的 → 阅读记录 | 已接（总览收在页内 page 0/1） |
| ROUTE_BOOK_MANAGE / ROUTE_CACHE | `MainRouteCache` | 书架 → 更多 → 书架管理 | 已接（'cache' 与 BOOK_MANAGE 同页） |
| ROUTE_READ_MANGA | `MainRouteReadManga` | 待详情页 owner 补 | 路由已通，入口待补 |
| ROUTE_CAST_EFFECTS | 上游阅读页内分区 | 朗读 → 变声器与背景音乐 | 已接（带 chapterIndex） |
| ROUTE_AI_CHAT | `MainRouteAiChat` | 我的 → AI 对话 | **页已交付但数据层无实现者，仍走占位** |

## 已知跨域约定

- 页面入口如果落在别人的域，**只加回调、不改对方 UI**，并在两边代码里都写「集成接线（agent-4）：…」，
  方便 owner 复核；本次 4 处跨域改动都按这个约定做的。
- `view/BookshelfView.ets` 早期注释写过「只可 import 不可改」，那是「003 波次不重写 View 层」的历史约束，
  不是硬规则：小的入口补充（回调 + 菜单项）允许，改结构/重写仍应等它归位到 ui/main/bookshelf/。
