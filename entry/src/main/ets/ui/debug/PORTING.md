# ui/debug PORTING 登记

> 本目录是调试/试点屏，不参与业务验收；登记只记「哪个副作用在哪收」。

## 注册项

| 项 | 判据 | 收口点 | 依据（文件:行） |
|---|---|---|---|
| CmpPilotScreen 的 CMP 控制器（`nativeApi.MainArkUIViewController()`） | SDK 公开面无显式释放成员：`ArkUIViewController` 只有 onPageShow/onPageHide/onSurfaceShow/onSurfaceHide/onBackPress/setParentScrollBridge/consumeOuterScroll | **SDK 无显式释放，onPageHide 收口已足**（`aboutToDisappear` 不在工厂返回类型上，调用方无显式释放可调） | 建：`entry/src/main/ets/ui/debug/CmpPilotScreen.ets:19`；收：同文件 `:45-47`；工厂类型：`entry/src/main/cpp/types/libentry/Index.d.ts:3` → `cmp/ohpm/@cpf-kmp-cmp/compose/src/main/cpp/types/libcompose_arkui_utils/Index.d.ts:18-42`（公开接口）/ `:44-134`（Internal 接口） |

#54 登记面：`docs/facts/lifecycle-no-side-effect.md`。
