# 交接文档（legado-harmony 移植）

> 生成时间：2026-12-03 07:3x（Asia/Shanghai）｜生成者：上一会话 Lead
> 树状态：`main @ 89e2677`（PR #65 合并后）｜新分支：`feat/ui-batch4`（已从 origin/main 检出，工作区干净）
> 上游 pin：`2e2c63c3a7d2786719919fd0b11a197af9cf29bd`（以 `UPSTREAM.lock` 为准）
> 本文只写**现状 + 已验证 + 怎么验 + 坑 + 救命**；数字均为实测，推算处标注「推算」。

## 0 接手第一步（自检，10 分钟）

```bash
cd /mnt/d/Project/legado-harmony/.dsh-ops/worktrees/m1int     # 本会话用的工作树
git log --oneline -3                     # 应为 89e2677 Merge pull request #65 ...
git status --porcelain                   # 应为空
OHOS_BASE_SDK_HOME=/opt/deveco-sdk/openharmony-sdk \
  HVIGOR_HOME=$PWD/.ohos-tools/node_modules bash scripts/build.sh   # 必须打印 BUILD SUCCESSFUL
node scripts/check-ui-tokens.mjs         # 必须 exit 0
node cases/audio-play/run.mjs --json     # pass=true（48/48）
node cases/cast-syntax/run.mjs --json    # pass=true（23 项）
node cases/dict-rule-edit/run.mjs --json # pass=true（8 项）
hdc -t 127.0.0.1:5555 shell aa dump -a | head -3   # 设备在则继续做点检
```

- 门禁清单不全也没关系：**先构建绿**，再谈其它。
- 若 `build.sh` 报 `hvigor not found`：`.ohos-tools/node_modules` 缺失，先 `bash scripts/setup-deps.sh`。

## 1 现状（数字为实测）

| 项 | 读数 | 口径 |
|---|---|---|
| `.ets` 文件 / 行数 | 1060 / 218,553 | `git ls-files "entry/src/main/ets/**/*.ets"` |
| `*Screen.ets` | 87 | 同上 |
| `cases/` | 66 个目录 | 含 2 个新增 runner（cast-syntax 23 项、dict-rule-edit 8 项） |
| 屏级实现度 | **A 80 / C 6 / D 13**（上游 99） | 实测于 `d877fcc`；此后又落 3 屏（听书/视频/多角色识别）→ **约 83/99 为推算** |
| 合并状态 | PR #55 #60 #62 #63 #64 #65 已合入 main | #65 = 41 提交 / 86 文件 / +8754 −117 |
| 未结 issue | 20 个 | 优先 #54 #49 #30 #32 #56 |

### 本会话最后一批（PR #65）带进 main 的东西

- **视图 9 屏**：隐私设置（含 Route 壳）、TTS 缓存、内置浏览器、高亮标签规则、词典规则、替换规则编辑、朗读 hub（对齐上游 7 项）、朗读配置、多角色识别、视频播放、听书播放（537 行）
- **听书控制层**（8 文件 ≈1900 行）：`model/audio/AudioPlay.ets`(387) → `service/audio/AudioPlayService.ets`(359) → `AudioPlayBackgroundTask.ets`(241) + `PlaybackCapsuleGateway.ets`(27, C 类) → `feature/audio/AudioPlayContract.ets`(282, 26 状态/26 动作) → `AudioPlayViewModel.ets`(336) → `AudioPlayCoordinator.ets`(230) → `AudioPlayWiring.ets`(180)
- **数据面**：`Book.ets` 38 个成员访问器 + `get config()` 懒建回写（对齐 `Book.kt:197-204`）；事件通道 14 常量（`EventBus.kt:7-19` 全 13 + sourceChanged）+ `SourceCallBack` 最小面；词典默认规则资产 570 字节 + `needUpDictRule` 版本迁移；`CastSyntaxStore.ets`(244) + `cast_prefs` 4 键
- **修掉的缺陷（点检抓出，非自述）**：`ConfigHost` 未分派 `PRIVATE`（隐私页一直是占位页）｜词典编辑保存覆写 `sortNumber`｜陈旧面板回滚未改字段｜「假成功」toast｜`ReplaceEdit` 指向不存在目标｜`chapterSize` 误用模拟章节数｜`loadPlayUrl` 越层直调私有方法｜15 处单向 `TextInput` 改双向绑定

## 2 已验证（有读数，可复算）

| 验证项 | 读数 | 证据位置 |
|---|---|---|
| 隐私设置六键落盘 | `private_enabled b:1` / `enter_group b:0` / `open_book b:0` / `app_start b:1` / `unlock_scope s:UntilBackground` / `grace n:30`；占位特征命中 0 | `docs/facts/theme-manage-source-debug-2026-12-02.md` |
| 朗读 hub 入口 | 3 项逐个进入并返回，落到真实页；背景音乐池/变声器本轮补入 | 同上 |
| 高亮标签/词典/替换三屏 | 新建/编辑/删除/改名的 DB 行数与前值后值全对 | 同上 |
| 词典默认数据迁移 | 冷启动后 `汉典|0`、`海词英文|1`、`百度汉语` 删除、二次启动不增行、`needUpDictRule=3` | 同上 |
| 多角色识别屏 | 组件 id 定位后 4/5 通过（池开始落盘、恢复默认落盘、提示即时消失、真实保存）；**剩余 1 条**：恢复默认后输入框显示不刷新 → 已修为 `$$this.X`（双向绑定）并入库，**未设备复验** | 同上 |
| 听书数据面 | `cases/audio-play` 48/48、`cases/book-readconfig` 28/28、`cases/cast-syntax` 23 项、`cases/dict-rule-edit` 8 项，均带变异可红 | 各 `cases/<id>/README.md` |
| CI | `pr-checks` 在 `08a9795`（合并 head）上 **success**；两次失败均因新 case 缺 `case.json`/`golden.json`，已修 | Actions 46948966607 等 |

## 3 怎么验（本仓固定手法）

- **构建**：唯一可信信号是 `BUILD SUCCESSFUL`（`bash scripts/build.sh`）。
- **装机**：`hdc -t 127.0.0.1:5555 install -r entry/build/default/outputs/default/entry-default-unsigned.hap`（**永远 `-r`，不要 uninstall**），然后 `hdc ... shell aa start -a EntryAbility -b io.legato.kazusa`。
- **设备读数**：`uitest dumpLayout -p /data/local/tmp/l.json` → `hdc file recv` → 按控件 `id`/`text` 找 `bounds` 再点；**禁止截图坐标**（已失败两次）。
- **DB 读数**：`/data/app/el2/100/database/io.legato.kazusa/entry/rdb/legado.db`（`sqlite3 -readonly`）；prefs 在 `/data/app/el2/100/base/io.legato.kazusa/haps/entry/preferences/legado_settings`（int 前缀 `n:`，string 前缀 `s:`，bool 前缀 `b:`）。
- **门禁**：`node scripts/check-ui-tokens.mjs`（exit 0）、`node scripts/check-case-conventions.mjs`、`node cases/<id>/run.mjs --json`、`git diff --check origin/main...HEAD`。
- **CI**：`pr-checks` 两步（`cheap-checks` 与 `slice-subset`）；平台故障时用 `workflow_dispatch` 手动重跑；**合并前必须看到当前 head 的 run 绿**（`CLEAN`/`mergeable` 不算证据）。

## 4 坑（本会话踩过，逐条有代价）

1. **零 import 的文件不进编译面**：`AudioPlayService.ets` 242 行接进 DI 那一刻才暴露 9 个错误。新文件必须给一个接线点，否则按死码登记。
2. **注释会骗人**：`MainScreen` 注释写「音频 → ROUTE_READ_ALOUD」，代码是 `ROUTE_AUDIO_PLAY`；设备点检照注释读，报了个假缺陷。
3. **路由/常量必须真实存在**：先 grep 定义处。自造常量名出现过 2 次（`ConfigRoutes.ALOUD_VOICES`、`ReplaceEditActivity`）；「新建」不等于「自造」——新建要同时改定义处与分派处。
4. **`TextInput({ text: this.X })` 是单向入参**：程序回写状态时输入框不刷新。必须 `$$this.X`；`@Prop` 上 `$$ ` 非法，需父层重建组件。全仓扫过 26 处，15 处改。
5. **`ForEach` key 不含可变字段** → 闭包持有旧 item → 编辑保存把未改字段回滚（词典规则连续复现两轮）。
6. **新 case 目录必须 `case.json` + `golden.json`**，runner 模式还要求 `id == 目录名` 且有 `run.mjs`；CI（cheap-checks）第 8 步会红。
7. **台账会过期**：`docs/known-deviations.md` 里「未修 / 无视频路由 / 事件只 1 类」三条当时已全部过期，误导过点检。改条目必须带提交号并能复算。
8. **构建可能读到旧快照**：实现者刚落盘时构建可能读旧文件；核 `mtime` 或重跑一次再判红。
9. **提交信息含 `$` 会被 shell 展开**（`$$` → PID），出现「改 2 双向绑定」这种后记；含 `$` 的提交信息用单引号。
10. **键盘遮挡底栏**：底部按钮点不到时先 `keyEvent Back` 收键盘，再点。
11. **别把「grep 没搜到」当「不存在」**：`BookDao.update` 明明在 `data/dao/BookDao.ets:185`，却被判成「无 DAO 写入口」，白立了一张卡。
12. **别把「某处见过」当「已经在了」**：上游默认数据真身在 assets JSON、要靠版本迁移写进 DB；说成「DB 里本来就有」会漏掉整个迁移。

## 5 救命（卡住时先看这里）

- 构建红但日志里 `grep Error` 抓不到：`LC_ALL=C perl -pe 's/\e\[[0-9;]*m//g' <log> | grep -a "Error Message"`。
- `hdc install` 失败：多半是签名/包名不一致，先 `hdc shell bm dump -a | grep legato` 看已装包。
- 模拟器掉了：`Emulator -start 'Pura 90 Pro' -instancePath /opt/deveco-sdk -imageRoot /opt/deveco-sdk -noWindow`，再 `hdc list targets`。
- CI 无 run：先查 `https://www.githubstatus.com`；平台正常就 `gh workflow run pr-checks.yml --ref <分支>`。
- 合并被 auto-merge 拦：它只检查 `cheap-checks` 是否 success，失败会留言 `<!-- automerge-gate -->`；看那条评论的结论即可。
- 大日志/大 diff 别贴进对话：写 `.tmp-work/` 再报路径（本仓 `/tmp` 每次调用私有，不通）。

## 6 在途与队列

**已完成（2026-12-03）**：工作流校对（`gate-triage`，全程只读）交付了**缺口表**（A–J 十条实现期硬规则的落点）、**失真表**（8 条，逐条带实证命令）、**工作流自检表**（`pr-checks` 11 个 step 的 fail-closed/fail-open 归属与本机复现命令）。产出已并入本文 §4「坑」与 `docs/subagent-dispatch.md` §五「实现期硬规则（可机检版）」；失真项已按实证修正（`docs/ci-tiering.md` 的 step 表与步数、`AGENTS.md` §4.3 的 case 池数字、全仓 `harmony/` 旧路径前缀）。**接手方不要重复派同一任务。**

**下一批可开工（按收益/阻塞排序）**：

| 顺序 | 事项 | 状态 | 说明 |
|---|---|---|---|
| 1 | `CastCapsuleStyle` 775 行整屏 | 数据面卡 A/B 已裁，**未开卡** | 卡 A：`CastCapsuleStyle` 13 字段 + `cast_prefs` 三键（`capsuleStyle_role|placeholder|bgm`）+ `signature` 自增 + 夜间 `resolved()`；卡 B：底图 `cast_capsule_images` + `saveImage/deleteImage`（content URI 风险最高，放最后） |
| 2 | `HtmlContent` 视图侧 | 已裁为 **C 类平台替身** | 用 `RichText`/`HtmlFormatter`；不要建数据面卡 |
| 3 | `ThemeListContent`（阅读器菜单弹层） | 数据已就绪 | 属 reader 域，放行 `ui/book/read/**` 才能做 |
| 4 | 听书播放页运行时点检 | **零读数** | DB 无 audio 书（`type` 位 audio=32，实测 264=local+text）；要么造一本 audio 书，要么如实记未验证 |
| 5 | 词典改名缺陷设备复验 | case 级已覆盖 | `cases/dict-rule-edit` 覆盖该缺陷；设备级两次被坐标法卡住，已换组件 id 法 |
| 6 | issue #54（58 文件只开不收）/#49（朗读门控）/#30（设备断言口径） | 未动 | #30 与本文 §3 的读法直接相关，建议优先并入 |
| 7 | `scripts/check-case-conventions.mjs` **CI 未调用** | 待办（二选一） | 它与 `pr-checks.yml` cheap-checks 第 8 步（内联 bash）是**两套实现**，规则会漂移：要么让 CI 直接调该脚本（单一来源），要么删脚本并写明内联版才是唯一口径 |
| 8 | `cheap-checks#11`（PR 正文检查）在 `push` / `workflow_dispatch` 上 **fail-open** | 待办（口径待定） | 现状是 `if: github.event_name == 'pull_request'` 整步跳过；若要求「任何事件都必须有 PR 正文」，改成显式跳过并 `::notice` 打印原因，否则会被当成通过 |

**尚未建卡的缺口**：`AudioPlayHost.simulatedTotalChapterNum` 端口已无调用方（待清理）；`changeTo/migrateTo`（依赖 `Book.migrateTo` + `WebBook` 网络层）；胶囊清理真实实现（当前是空替身，C 类已登记）。

## 7 冻结与已裁决（不要重新讨论）

- 三层口径：**数据面 1:1（要 case/golden）**；**控制层只要求逻辑一致（不产 golden）**；**视图片只要求功能点与方位一致**；**渲染核心整体归前端面**（2026-12-02 用户裁定）。
- 上游有 bug 就照抄（B 类登记），不在本仓修上游；例：`isPlayToEnd(0,0,1,0)=true`。
- 听书播放器用**整页路由**承载（上游是 Morph overlay）→ C 类已登记。
- `HtmlContent` 判 C 类（不建数据面卡）；`PrivateLockedContent` 不做（上游该 pin 下零调用点）。
- 合并规矩：**当前 head 的 pr-checks 绿才合**；`CLEAN`/`mergeable` 不算；平台故障期不合并，等 `workflow_dispatch`。
- 分工规矩（用户令）：**Lead 只调度**，分析/裁决交子代理；Lead 只做构建、提交、装机、合并。

## 8 验证缺口（如实）

- 真机 0 台，全部读数来自模拟器 `127.0.0.1:5555`。
- 听书播放页、视频播放页**零运行时读数**（无 audio / isVideo 书）。
- 词典改名缺陷**只有 case 级证据**，设备级未复验成功。
- 主题 `WithTheme` 引擎未验；胶囊外观在正文的生效面未验（渲染核心另卡）。
- 本交接的数字快照对应 `main @ 89e2677`；接手后请用 §0 命令重新取一遍再决策。
