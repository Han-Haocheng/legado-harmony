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

<!-- sdk-sig append below -->
<!-- `node scripts/sdk-sig.mjs <符号> --update-index` 把结论追加到本行之后；「已查无」同样回写 -->

## 相关

- 本机 26.0.1 的 sysResource：`hms/ets` 与 `openharmony/ets/build-tools/ets-loader/sysResource.js` 双份；值表 `previewer/common/resources/entry/resources.txt`（#183 W4 工程注记）。
