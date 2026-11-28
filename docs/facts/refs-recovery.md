# 冷 refs（`.refs/`）重建与回填（2026-11-29 实测）

树 sha：`harmony/feat-m1 @ 4aab752eb`｜日期：2026-11-29｜状态：**实测**
证据落盘：`harmony/.tmp-work/reports/gate-b35.json`（事故态）、`_refs-stage/`（重建后的 28 条闭包镜像）、`gate-b35-fix-stage.json`（staging refs 上重跑）、`gate-b35-fix.json`（回填真实 `.refs` 后重跑）、`l1-merge.json`（全量 `--changed --no-cache`）、`l1-merge.err`、`l2-merge.log`。

## 1. 现象

批次门禁 `--changed` 一度 `pass=false counts={ran:51,pass:22,fail:29}`，逐条分类（`extract-failids.mjs` 产出 29 行）：

| 类别 | 条数 | 失败阶段 | 直接原因 |
|---|---|---|---|
| 闭包缺失 | 9 | `case.ts` → `prepare:FAIL(exit 2)`，detail 含 `closure 缺失` | 冷 `.refs/<lane>/<case>/closure-min` 只剩 `Main.kt` |
| 闭包残缺 | 19 | `case.ts` → `golden:FAIL(exit 1)` | `gen-golden` fail-closed：`编译退出码 1；fail-closed：N 处未解析引用`，`runs:0` |
| README 违规 | 1 | `conventions` | `pdf-book-parser` 缺「复现」块与「证据边界」段（与 refs 无关，已单独修） |

**这不是鸿蒙侧回归**：19 条的 `conventions` 与 `adapt` 都是 PASS，golden 因闭包不干净而根本没跑起（`runs:0`）。

## 2. 真身与镜像

- 冷 refs 真身 = **仓库根** `.refs/`（不是 `harmony/.refs/`，该目录不存在）。
- 门禁实际读的是**热镜像**：`gate-harmony-slice.mjs` 的 `childEnv()` 注入 `ARKTS_PORT_CASE_REFS`，默认指 `harmony/.tmp-work/refs/`。
- 所以「修冷 refs」必须**回填到冷**再由 `prepare.mjs --refs <冷根>` 或门禁自行同步；只改热镜像，下一次重新生成照样红。
- `.refs/` 与 `.tmp-work/` **都不入库**：新克隆/新工作树没有闭包，必须按 §3 重建，不能假设仓库自带。

## 3. 重建配方（逐条可复算）

```bash
export PATH=$HOME/.local/bin:$PATH
# 3.1 取入口与 lane（入口取 case.json 的上游首个路径，lane 取 prepare.mjs 里的 resolve 参数）
node -e "const c=require('./harmony/cases/<id>/case.json');console.log(c.upstream.paths[0])"
grep -o 'resolve(refs, "[a-z0-9]*/' harmony/cases/<id>/prepare.mjs

# 3.2 重建闭包（b2 与跨模块切片用 --root <repo>/app 视角；出现 unresolved.kind=internal 再回退 --root <repo>）
apk2hap extract-closure --root /mnt/d/Project/legado-with-MD3/app \
  --entry src/main/java/io/legado/app/<...>.kt \
  --out /mnt/d/Project/legado-with-MD3/.refs/<lane>/<id>/closure-min --json

# 3.3 自检（≥2 个 .kt 才算真闭包；只有 Main.kt 一定是残缺）
find .refs/<lane>/<id>/closure-min -name '*.kt' | wc -l

# 3.4 逐条 prepare（把 refs 指向冷根，失败会立刻报 closure 缺失/未解析）
node harmony/cases/<id>/prepare.mjs --refs /mnt/d/Project/legado-with-MD3/.refs
```

回填（本轮由 Lead 执行，因为子代理沙箱对 `.refs` 只读）：

```bash
for l in b1 b2 s1 s2; do cp -a harmony/.tmp-work/reports/_refs-stage/$l/. .refs/$l/; done
```

## 4. 结果（实测数字）

| 步骤 | 命令 | 结果 |
|---|---|---|
| staging refs 逐条 prepare | `node cases/<id>/prepare.mjs --refs <stage>` ×28 | 28/28 `rc=0` |
| staging refs 门禁 | `gate-harmony-slice.mjs --rerun-failed --refs <stage>` | `pass=true counts={ran:31,pass:31,fail:0,skippedCached:21}` |
| 回填后真实 `.refs` 门禁 | `--rerun-failed --json > gate-b35-fix.json` | `pass=true counts={ran:18,pass:18,fail:0,skippedCached:34}` |
| 合并前全量 L1 | `--changed --no-cache --base origin/main` | `pass=true counts={ran:52,pass:52,fail:0,skippedCached:0,skippedNotSelected:0}`，wall 243 s |

回填后冷 `.refs` 共 12 个 lane、`closure-min` 递归 `.kt` 265 个，46 条 case 的闭包 ≥2 文件。

抽样反证（非 `NO_ITEMS` 假绿）：`ai-chat-repository` 13 项 / `concurrent-rate-limiter` 13 项 / `rss-repository` 18 项，均 `verdict=PASS fidelity=100 missing=0`。

## 5. 坑

- **子代理沙箱写不了 `.refs`**（drvfs 只读）：`touch .refs/x` 报「只读文件系统」且会话无审批提权 → 重建只能落 staging，回填必须由有写权的会话执行。
- **`closure 缺失：<repo>/.refs/...` 的路径是「默认 refs 根」，不一定是你传的那个**：prepare 按传入 `--refs` 解析，报错文案固定写默认根，别据此判断是哪个根的锅。
- **`--root <repo>` 与 `--root <repo>/app` 不是等价视角**：缩根后闭包路径前缀变 `src/main/...`，`:modules:book` 符号缺失；本轮 22 条 b2 闭包用 `--root <repo>/app` 重建即全部通过。
- **`s1`/`s2` 是共享闭包**：回填会覆盖 `.refs/s1/closure-min`、`.refs/s2/closure-min`，只影响 `regex-cast-store` 与 `cache-download-state-store` 两条，两条均已绿。
- **`--rerun-failed` 只重跑上一份报告里的红项**：它绿了不代表全量绿；合并前必须再跑一次 `--changed --no-cache`（52 条）。
