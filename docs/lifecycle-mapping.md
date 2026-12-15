# 生命周期与触发点对照表

用途：控制层与视图侧的「副作用什么时候收尾」不靠记忆，按这张表逐项对。
判据（2026-12-02 用户裁定）：控制层只要**逻辑一致**，但**有开必须有收**——这一条不放宽。

## 1. 上游用了哪些钩子（实测）

pin `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`，范围 `app/src/main/java/**/*.kt`：

```
grep  "override fun <钩子>" 的命中次数
onCreate=36   onStart=38   onDestroy=20
onPause=4     onStop=4     onResume=3
onConfigurationChanged=5     onNewIntent=1   onSaveInstanceState=1
onActivityResult=0  onBackPressed=0  onWindowFocusChanged=0
```

另有 `App.kt`（Application 级）与若干 `: Service` / Worker 形态（后台播放、下载、备份）。

## 2. 鸿蒙对应物与时机差异

| 上游 | 鸿蒙对应 | 时机差异（决定谁兜底） |
|---|---|---|
| `Activity.onCreate` | `NavDestination` 内 `aboutToAppear` / `onPageShow` | `aboutToAppear` 只在组件**首次创建**时触发；页面在栈里被保留再回来不再触发 |
| `Activity.onStart/onResume` | `onPageShow`（`@Entry` 页）/ `aboutToAppear` | 弹层（`bindSheet`/`bindContentCover`）覆盖**不算**页面切换，不触发 `onPageHide` |
| `Activity.onPause` | `onPageHide` / 应用级 `onBackground`（`UIAbility`） | **没有「被遮挡就触发」的等价钩子**；页面被覆盖但没销毁时两边都不触发 |
| `Activity.onStop` | `onPageHide` + `aboutToDisappear` | 前者时机晚于 onStop，后者只在**销毁**时 |
| `Activity.onDestroy` | `aboutToDisappear` | `Navigation` 页面栈可保留页面，**销毁 ≠ 离开** |
| `Application.onCreate` | `UIAbility.onCreate` / `AbilityStage.onCreate` | 时机相近，但进程可能被系统提前回收 |
| `Service`（后台播放/下载） | `AVSession` + 长时任务 + `TaskPool`/`Worker` | 鸿蒙后台有**配额与类型限制**，不能长期常驻 |
| `BroadcastReceiver` | `commonEventManager.subscribe` | **必须显式 `unsubscribe`**，没有系统代管注销 |
| `ContentObserver`/`connectivity` | `connection.on('netAvailable')` / `observer.on` | **必须显式 `off`** |
| `WindowInsetsController`（隐藏系统栏） | `window.setWindowSystemBarEnable` | 隐藏后**必须还原**，否则后续页面没有状态栏 |
| `onConfigurationChanged` | `环境变化`（`onConfigurationUpdate`）/ 组件重建 | 鸿蒙按组件重建 + 状态管理，不回调同一对象 |

## 3. 必做收尾清单（按副作用类型，逐项勾）

| 副作用 | 开在哪 | 收在哪 | 漏了会怎样 |
|---|---|---|---|
| `setInterval` / 自动翻页 / 播放计时 | `aboutToAppear` | `aboutToDisappear` **+ `onPageHide`** | 后台继续跑，耗电、回来页已翻走 |
| 事件订阅（`commonEventManager`） | `aboutToAppear` | `aboutToDisappear` 里 `unsubscribe` | 泄漏，切后台仍收事件、无用重绘 |
| 网络/连接监听（`connection.on`） | `aboutToAppear` | `off` | 同上 |
| 系统栏隐藏 | 进入阅读器时 | 退出时还原 | 后续页面没有状态栏 |
| 大对象（位图/解析器/临时文件） | 创建处 | `aboutToDisappear` | 内存上涨，长读崩 |
| 进度/配置落库 | 交互点（翻页等） | **`onPageHide` 再存一次** | 停留不动直接退出 → 位置回退 |
| 长任务（朗读/下载/备份） | 用户触发 | 显式取消 + 状态可恢复 | 后台被杀后状态不一致 |

## 4. 本端现状（实测，2026-12-02）

```
grep -rl '<钩子>' entry/src/main/ets --include=*.ets | wc -l

aboutToAppear            files=68
aboutToDisappear         files=11     ← 开 68 / 收 11
onPageShow               files=1
onPageHide               files=1
onBackPress              files=5
commonEventManager       files=0      ← 广播类收尾根本没做
setWindowSystemBarEnable files=0      ← 系统栏隐藏/还原根本没做

comm -23 实测：58 个文件有 aboutToAppear 但无 aboutToDisappear
```

**58 不等于 58 个缺陷**：不用订阅、不开定时器、不隐藏系统栏的页面天然不需要收尾。

> 逐文件判定与登记面（#54；最新读数 **76**，含复算命令、判据与自检脚本）：见 [`docs/facts/lifecycle-no-side-effect.md`](facts/lifecycle-no-side-effect.md)。
> `view/ReaderView.ets` 已补 `aboutToDisappear`（:420），本卡开卡时点名的缺口已不复现。
判法是逐个看 §3 表——「这个文件的 `aboutToAppear` 里开了什么副作用？」开了才需要收，没开就在 `PORTING.md` 记一行「无副作用，无需收尾」。

已知具体缺口：

- `view/ReaderView.ets`：只有 `aboutToAppear`（:268），无 `aboutToDisappear` / `onPageHide`；
  进度 `saveProgress` 只挂在 5 个交互点（:1278/:1332/:1424/:1508/:1517），**没有「离开时再存一次」**。
- 自动翻页定时器与事件订阅的收尾位置未逐项核。

## 5. 施工口径

1. **不追求与上游钩子一一对应**（时机本来就不同），只要求「每个副作用有明确的开处与收处」。
2. 页面级收尾同时挂 `aboutToDisappear` 与 `onPageHide`：前者管销毁，后者管被遮挡/切后台。
3. 只能用 `aboutToAppear` 打开的副作用，必须在同文件里写注释指明收处在哪一行；没有就补齐。
4. 新增页面按 §3 表逐项自查，缺项在 `PORTING.md` 记一行「无收尾：<副作用>，原因」。

## 6. 复算命令

```bash
# 本端：只开不收的文件（应为 0）
comm -23 \
  <(grep -rl 'aboutToAppear' entry/src/main/ets --include=*.ets | sort) \
  <(grep -rl 'aboutToDisappear' entry/src/main/ets --include=*.ets | sort)

# 上游钩子分布
git -C /mnt/d/Project/legado-with-MD3 grep -c 'override fun onPause' 2e2c63c -- 'app/src/main/java/**/*.kt'
```
