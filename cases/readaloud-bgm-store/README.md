# readaloud-bgm-store

readaloud 批 5（backend-gap-audit A② 实现，#567，含批 4 遗留 BgmScenePort 真身归位）。被测对象：
- help/readaloud/bgm/BgmPoolStore.ets（511 行 / 上游 425）
- help/readaloud/bgm/BgmPoolTransfer.ets（408 行 / 上游 406）
- help/readaloud/bgm/BgmSceneStore.ets（268 行 / 上游 243）

## 上游 pin → 落点

| 上游（pin 2e2c63c3） | 本端落点 | 口径 |
|---|---|---|
| help/readaloud/cast/BgmPoolStore.kt(425) | help/readaloud/bgm/BgmPoolStore.ets | 1:1+golden |
| help/readaloud/cast/BgmPoolTransfer.kt(406) | help/readaloud/bgm/BgmPoolTransfer.ets | 1:1+golden（zip 力学=Port） |
| help/readaloud/cast/BgmSceneStore.kt(243) | help/readaloud/bgm/BgmSceneStore.ets | 1:1+golden |

## 场景表（14）

| # | 场景 | 断言 |
|---|---|---|
| 01 | fade/volume | 默认值/设置读回/volumeVersion 自增 |
| 02 | 本地导入 | 同名跳过/added 计数/时长大小取自副本 |
| 03 | renameTrack | 连带场景标记（renameTrackInPools）+重名拒 |
| 04 | 分组树 DFS | 路径/depth/孤儿按根层 |
| 05 | listPools+poolDetail | 计数（存活配乐）/池内顺序 |
| 06 | playableTracksOfPool | 启用成员 ∩ 副本在 ∩ 池启用 |
| 07 | 池 CRUD | create/重名拒/update |
| 08 | dissolve+环拒 | 子组池上提/环检测 32 护栏 |
| 09 | exportZip | 缺失副本不进包/entryName 净化/池名归属 |
| 10 | importZip roundtrip | 同名复用/新行复制/归属增量/池创建 |
| 11 | paragraphTexts 真身归位 | ReaderChapterSourceParser 段落映射 |
| 12 | labels+activeMark | 池空行不产出胶囊/最近标记含空池 |
| 13 | put volume 保留 | null=保留用户手调音量 |
| 14 | resolve 三态 | 指定单首→池内随机/停用 null |

## 批 3 遗留归位

- **BgmSceneStore.paragraphTexts 真身**：ReaderChapterSourceParser.parse +
  AndroidReaderHtmlSemanticTextResolver（场景 11 断言）。批 3 AiSceneAssignUseCase 的
  「段落序号 = ChapterContentPort 数组下标」偏差随真身归位（UseCase 经 BgmSceneStore 走真解析）。
  AndroidReaderHtmlSemanticTextResolver 未移植（android.text.Spanned 依赖）→ 本端传 null；
  显式 HTML 段落 requireNotNull 抛错（上游同语义）；纯文本段落不受影响（known-deviations 登记）。

## 文件锚（改动后必须同步更新本表）

| 文件 | sha256 |
|---|---|
| cases/readaloud-bgm-store/case.json | （由 PRODUCT_PIN_SHA 钉机制覆盖） |
| cases/readaloud-bgm-store/src/prepare.mjs | 同上 |
| cases/readaloud-bgm-store/src/scenarios.ts | 同上 |
| cases/readaloud-bgm-store/golden.json | 同上 |

## 证据边界（替身可证/失效范围）

- **BgmFsPort（平台替身档 4）**：exists/copy/sizeOf/remove/readDuration/collisionFreeName/
  writeTextFile/readTextFile。内存文件表实现；可证 = 存储编排语义；失效 = 真实文件系统/音频解码
  （readDuration 回 0；产品接线侧用 CoreFileKit 落）。
- **BgmZipArchivePort（平台替身档 4）**：pack/unpack。case 内存 bag 实现（含路径/大小/条目数
  上限校验语义）；失效 = 真 zip 二进制力学（产品接线侧 CoreFileKit 或三方库落）。
- **Math.random 非确定性**：resolve 池内随机取曲；golden 用单元素池规避（场景 14）。
- **DAO 替身**：内存数组承载 BgmPoolDao/BgmSceneDao 全方法面；失效 = SQL 面。
- **prepare.mjs 闭包基座修复**：自动闭包的 URL base 由「文件路径」改为「文件目录」
  （前几张 case 的闭包基座有 off-by-one，靠手工 COPY_SET 补齐掩盖；本卡起修正，
  前卡不受影响——手工补齐等价）。

## 复现

```bash
apk2hap case --case cases/readaloud-bgm-store --json
PATH="$HOME/.local/bin:$PATH" node scripts/gate-harmony-slice.mjs --case readaloud-bgm-store --no-cache --json
node scripts/check-case-pin-drift.mjs --changed --json
node scripts/check-no-dup.mjs
```