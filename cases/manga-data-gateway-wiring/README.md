# manga-data-gateway-wiring —— 漫画数据链接线（控制层，issue #353 PR1）

被测链路：

```text
ui/book/manga/MangaReaderModel.ets
  -> domain/gateway/MangaReaderDataGateway.ets#loadChapter
    -> data/repository/manga/MangaReaderDataRepository.ets#loadChapter
      -> LocalMangaLoader（本地 CBZ/zip）  |  仓储内部 MangaChapterPageLoader（其余）
```

上游对照（pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`，本机工作副本 `/mnt/d/Project/legado-with-MD3`）：

- `ui/book/manga/MangaReaderViewModel.kt` —— 章节页加载走 `MangaReaderDataGateway.loadChapter`；
- `data/repository/manga/MangaReaderDataRepository.kt` —— 网关实现（内部 `MangaChapterPageLoader`；本地书另走 `LocalMangaLoader`）；
- `data/repository/manga/LocalMangaLoader.kt` / `MangaChapterPageLoader.kt` / `domain/gateway/MangaReaderDataGateway.kt`。

## 证据边界（本 case 不产 golden）

本 case 是**控制层**判据（AGENTS.md §2「控制不产 golden」）：断言的是**接线事实**——
「模型是否经网关取章页」「仓储是否按上游分派到本地加载器」「图源 canonical 是否仍唯一」。
上游逐字等价不在本 case：`extractImageUrls` 的 1:1 由 `cases/manga-page-source-extract` 承担（sha256 钉住）。
本 case 不声明任何 fidelity / 等价结论，只给源级可断言读数。

已知边界：三条判据读的是源文本，产品换了实现但符号形状不变时不会变红；
为此 w4 用**独立实现的锚点复算**（逐行扫描，不复用同一正则）作棘轮，并强制 `totalItems=10`（NO_ITEMS 不算通过）。

## 复现

```bash
node cases/manga-data-gateway-wiring/verify.mjs --stage all --json
node cases/manga-data-gateway-wiring/verify.mjs --stage w4
node scripts/gate-harmony-slice.mjs --case manga-data-gateway-wiring --json
```

判据：`pass=true` 且 `totalItems=10`；证据落 `out/manga-data-gateway-wiring/evidence.json`。

## 阶段与判据

| 阶段 | 断言 | 判据 |
| --- | --- | --- |
| w1 | 模型不再直连 loader | `from './MangaChapterPageLoader'` / `private readonly loader: MangaChapterPageLoader` / `new MangaChapterPageLoader(` 三处计数为 0，gateway import 为 1 |
| w2 | 仓储按上游分派 | `isLocal(book) && localMangaLoader.supports(book)`、`localMangaLoader.load`、`localMangaLoader.chapters`、domain 投影各 1 |
| w3 | canonical 唯一 + loader sha 钉 | 全 `entry/src/main/ets` 只有 `MangaChapterPageLoader.ets` 定义 `static extractImageUrls(`，且该文件 sha256 === `LOADER_SHA`（钉形②，`check-case-pin-drift` 同源识别；#375 亦钉该文件） |
| w4 | 主断言 + 锚点复算 | 10 项主断言全等 + 独立逐行复算 5 个行号、旧引用 0、视图注入 1 一致 |

## 未验证项（设备）

- 本地 CBZ 打开后 `loadChapter` 是否真落到 `LocalMangaLoader.load`、页序是否按 `compareAlphanum`；
- 网关往返的实际耗时与失败弹层表现。

以上需装机点检；本 case 与构建只覆盖静态与编译面。
