# docs/facts/sdk-signature-index.md — API 签名索引

纪律见 CONTRIBUTING「API 签名索引纪律」：先查本页 → `node scripts/sdk-sig.mjs <符号>` → 翻 d.ets → `--update-index` 回写（含「已查无」也回写）。
环境：DevEco SDK 26.0.1（`/opt/deveco-sdk/HarmonySDK/26.0.1/{hms,openharmony}/ets/{api,kits}`）。
证据口径：2026-12-13 实测，树 @ d8c58f4；d.ets 行号随 SDK 版本漂移，引用旧结论必须带 SDK 版本。

| 符号 | 结论 | 位置 | @since | 日期 |
|---|---|---|---|---|
| `TitleBarContentOptions` | interface 存在；字段 title / menu / backIcon / stackBuilder / stackBuilderComponent，**无 Search 字段**（1850–1920 无命中） | hms/ets/api/@hms.hds.hdsBaseComponent.d.ets:1860（注释块 :1855） | 6.0.0(20)（注释）/5.1.0(18)（声明行上邻），两处不一致未消歧 | 2026-12-13 |
| `HdsNavigationTitleBarOptions` | 字段 padding / style / content / enableHoverMode / avoidLayoutSafeArea，**无 Search 字段** | 同上 :1980 | — | 2026-12-13 |
| `HdsNavigation` `titleBar(options)` | `HdsNavigationAttribute.titleBar` :2205；`HdsNavDestinationAttribute.titleBar` :2547 | 同上 | — | 2026-12-13 |
| `HdsNavigation` 组件 | `export declare const HdsNavigation` | 同上 :2509 | 5.1.0(18) | 2026-12-13 |
| `HdsTabs` 组件 | `export declare const HdsTabs` | 同上 :5046 | 6.0.0(20) | 2026-12-13 |
| `HdsTabsFloatingStyle` | `export declare interface` | 同上 :5380 | 6.1.0(23) | 2026-12-13 |
| `HdsTabs` `barFloatingStyle` | 存在 | 同上 :5688 | 6.1.0(23) | 2026-12-13 |
| `ActionBarButtonOptions.onClick` | **存在** `onClick?: Callback<void>`——#183 W4「HdsActionBarButton 无 onClick」在 26.0.1 不成立；W4 记录的 d.ets:316 行号与 26.0.1 现文件不符 | hms/ets/api/@hms.hds.HdsActionBar.d.ets:175（interface :123） | 6.0.0(20) | 2026-12-13 勘误 |
| `HdsActionBarButton` | 26.0.1 d.ets **查无此组件名**（@hms.hds.HdsActionBar.d.ets 全文 752 行无命中；可用形态是 ActionBarButtonOptions + primaryButton/startButtons/endButtons） | — | — | 2026-12-13 勘误 |
| `@kit.ReaderKit` | kit 存在，导出 bookParser / ReadPageComponent / readerCore；openharmony 侧 kits 无此 kit——仅 HMS 面 | hms/ets/kits/@kit.ReaderKit.d.ts | 5.0.4(16) | 2026-12-13 |
| HosTokens 档位 | 过渡层（#172 裁决 4）保留不转正；sys.* 1:1 映射方案（10 高频键可用表 + background/emphasize/success 3 例外）见 #183 W4-v2 收口评论，此处不复制（单源） | entry/src/main/ets/ui/theme/HosTokens.ets 头注 | — | 2026-12-13 |
| `sys.*` 高频键 | `ohos_id_color_background` / `ohos_id_color_text_primary(_secondary/_tertiary)` / `ohos_id_color_list_separator` / `ohos_id_corner_radius_default_m(_l)` / `ohos_id_corner_radius_level1` / `ohos_id_text_size_body1(_body2)` / `ohos_id_color_comp_background_tertiary` 族在 26.0.1 全可用（编译期表 + 运行时值双证，见 #183 W4 评论） | — | — | 2026-12-13 |

| `pasteboard.getSystemPasteboard` | 存在；SystemPasteboard.getData():Promise<PasteData> / getDataSync():PasteData；PasteData.getPrimaryText():string | openharmony/ets/api/@ohos.pasteboard.d.ts:254/1288/1302/720 | — | 2026-12-14 |
| `scanBarcode.startScanForResult` | 存在 `(context, options?): Promise<ScanResult>`；ScanOptions 为 interface（scanTypes?: Array<scanCore.ScanType>）；ScanResult.originalValue: string；系统扫码 UI 相机权限预授权（:14-15 注释）；ScanType.QR_CODE=11 | hms/ets/api/@hms.core.scan.scanBarcode.d.ts:180/198 + @hms.core.scan.scanCore.d.ts:140；@kit.ScanKit 导出 scanCore/scanBarcode/customScan/detectBarcode/generateBarcode | 4.1.0(11) | 2026-12-14 |
| `DocumentViewPicker` / `DocumentSelectOptions` | 存在；constructor(context) 推荐形态；select(options?): Promise<Array<string>>；fileSuffixFilters / maxSelectNumber 语义见 facts/harmony-file-picker.md | openharmony/ets/api/@ohos.file.picker.d.ts:628（DocumentSelectOptions :420） | — | 2026-12-14 |
| `sdk-sig.mjs pasteboard/scanBarcode/DocumentViewPicker` | 符号名直查 0 命中（工具按 d.ets 声明符号检索，命名空间形 API 查不到）→ 按文件名直翻 d.ts，结论如上三行 | scripts/sdk-sig.mjs | — | 2026-12-14 |
<!-- sdk-sig append below -->
| `customMethod` | **存在** `customMethod?: string`（@since 23；注释「Custom request method. For example, when the WebDAV extension protocol is implemented, customMethod has a higher priority than method.」，并写明服务端不支持/方法不合协议时的 405/501 与 400/405 语义）。首查误判「已查无」是 `sdk-sig.mjs` 检索 regex 漏判：模式 `symbol\s*[=:]` 匹配不到可选成员的 `?:`（同文件 `method?: RequestMethod` 同理），**不是** API 不存在 | openharmony/ets/api/@ohos.net.http.d.ts:416（注释 :401-410）；`/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/@ohos.net.http.d.ts` 同行同内容 | 23 | 2026-12-15 |
| `onMeasureSize` | **普通组件面查无**：26.0.1 全 `openharmony/ets` + `hms/ets` 只有组件声明文件 `common.d.ts`（及其 ets-loader 声明副本）与 api-version 元数据 `ArkUI.json` 含该符号，声明唯一在 **`BaseCustomComponent`**（`declare class BaseCustomComponent extends CommonAttribute`）——即只能写在 `@Component`/`@ComponentV2` 自定义组件上，不能像卡面设想的那样挂在普通 `Text` 等内置组件上（`CommonAttribute`/`CommonMethod` 无此属性） | `openharmony/ets/component/common.d.ts:26511`（注释 `@since 10` 见 :26484/:26509；class :26370）；ets-loader 声明副本 `openharmony/ets/build-tools/ets-loader/declarations/common.d.ts` 行号同形；openharmony 26.0.0 同形声明 :24639（class :24535） | 10 | 2026-12-15 实测更正（**卡面曾按「普通组件上存在」的口径提出**；W2 #394 因此改用 `onAreaChange` + `TextController.getLayoutManager().getLineCount()` 做设备对拍） |
<!-- `node scripts/sdk-sig.mjs <符号> --update-index` 把结论追加到本行之后；「已查无」同样回写 -->

## 相关

- 本机 26.0.1 的 sysResource：`hms/ets` 与 `openharmony/ets/build-tools/ets-loader/sysResource.js` 双份；值表 `previewer/common/resources/entry/resources.txt`（#183 W4 工程注记）。
