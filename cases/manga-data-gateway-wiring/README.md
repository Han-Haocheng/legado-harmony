# manga-data-gateway-wiring —— 漫画数据链接线（控制层）

被测链路（issue #353 PR1）：

```text
ui/book/manga/MangaReaderModel.ets
  -> domain/gateway/MangaReaderDataGateway.ets#loadChapter
    -> data/repository/manga/MangaReaderDataRepository.ets#loadChapter
      -> LocalMangaLoader（本地 CBZ/zip）  |  仓储内部 MangaChapterPageLoader（其余）
```

上游：`ui/book/manga/MangaReaderViewModel.kt` 的章节页加载走 `MangaReaderDataGateway.loadChapter`（pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`）。

## 证据边界（本 case 不产 golden）

本 case 是**控制层**判据（AGENTS.md §2「模型对齐 + 操作结果可断言」），**不是 1:1 面**，因此不产 golden、不参与
`gate-harmony-slice --changed` 的切片选择（runner 模式由门禁自动排除）。它断言的是**接线事实**：
「模型是否经网关取章页」「仓储是否按上游分派到本地加载器」「图源 canonical 是否仍唯一」。
上游逐字等价由 `cases/manga-page-source-extract`（`extractImageUrls`，sha256 钉住）承担。

已知不与产品表现同步的边界：三条静态断言读的是源文本，产品换了实现但字符串形状不变时断言不会变红；
为此 w4 用**独立实现的锚点复算**（逐行扫描而非同一正则）作为棘轮，并输出 `totalItems`。

## 阶段与判据

| 阶段 | 断言 | 判据 |
| --- | --- | --- |
| w1 | 模型不再直连 loader | `from './MangaChapterPageLoader'` / `private readonly loader: MangaChapterPageLoader` / `new MangaChapterPageLoader(` 三处计数为 0，且 gateway import 为 1 |
| w2 | 仓储按上游分派 | `isLocal(book) && localMangaLoader.supports(book)`、`localMangaLoader.load`、`localMangaLoader.chapters`、domain 投影各 1 |
| w3 | canonical 唯一 | 全 `entry/src/main/ets` 只有 `MangaChapterPageLoader.ets` 定义 `static extractImageUrls(`，且该文件仍在 #375 钉住形态 |
| w4 | 主断言 + 锚点复算 | 10 项主断言全等（接线点/调用点/参数形状/旧引用计数），锚点逐行复算 5 行号 + 旧引用 0 + 视图注入 1 一致 |

## 复跑

```bash
node cases/manga-data-gateway-wiring/run.mjs --json          # all：w1..w4
node cases/manga-data-gateway-wiring/run.mjs --stage w4       # 只跑主断言
```

判据：`pass=true` 且 `totalItems=10`（NO_ITEMS 不算通过）。证据落 `out/manga-data-gateway-wiring/evidence.json`。

## 未验证项（设备）

- 本地 CBZ 打开后 `loadChapter` 是否真落到 `LocalMangaLoader.load`、页序是否按 `compareAlphanum`；
- 网关往返的实际耗时与失败弹层表现。

以上需装机点检，本 case 与构建只覆盖静态与编译面。
