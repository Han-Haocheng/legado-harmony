# 鸿蒙文件选择器 API 事实（DocumentSelectOptions / selectMode）

树 sha：`harmony/ohos7 @ f4b00a7f0`｜日期：2026-11-28｜状态：**实测-文档**（读本机 SDK d.ts + 官方文档摘录；未跑真机/2in1）｜出处：`/opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/@ohos.file.picker.d.ts`、gitee `openharmony/docs` 的 `zh-cn/application-dev/file-management/select-user-file.md`

## 命令与取证

```bash
grep -n 'defaultFilePathUri\|fileSuffixFilters\|maxSelectNumber\|selectMode\|authMode\|multiAuthMode\|multiUriArray\|mergeMode' \
  /opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/@ohos.file.picker.d.ts
sed -n '455,480p' /opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/@ohos.file.picker.d.ts   # maxSelectNumber 注释
sed -n '307,333p' /opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/@ohos.file.picker.d.ts   # DocumentSelectMode
```

## 结论

| 事实 | 值 | 出处（行号） |
|---|---|---|
| `DocumentSelectOptions` 字段数 | **8**：`defaultFilePathUri` / `fileSuffixFilters` / `maxSelectNumber` / `selectMode` / `authMode` / `multiAuthMode` / `multiUriArray` / `mergeMode` | d.ts **430 / 451 / 471 / 480 / 497 / 511 / 523 / 535** |
| 有没有第三个「单/多选」开关 | **没有**。单/多选由系统 picker 交互决定，代码侧没有独立布尔开关 | 同上 8 字段穷举 |
| `DocumentSelectMode` 枚举 | `FILE=0` / `FOLDER=1` / `MIXED=2`，是**文档类型**（选文件/选目录/混选），**不是单/多选** | d.ts **307–333** |
| `selectMode` 设备差异 | 官方文档：「该参数在 **2in1 设备中可正常使用，在其他设备中无效果**」 | select-user-file.md |
| `maxSelectNumber` 语义 | API 20 及更早：一次最多 500（默认 500）；API 21+：**数量不限制**（建议单次 ≤ 10000）；API 23+ 同「不限制」 | d.ts **455–470** 注释、字段 **471** |

**推论（API 26 手机形态模拟器）**：`maxSelectNumber=20` **不是开关**（它只是上限，调小不会让 picker 变单选）；`selectMode` 在手机形态**无效果**。「进多选 UI 但单击即返回」是**系统 picker 交互**，代码侧无从强制；要真正做到「一次点多个文件再确认」，只能自建目录浏览/多选页（新功能，不是调参问题）。

## 未验证

- **2in1 设备**上的 `selectMode` 行为（文档称可用，本机无 2in1 设备/模拟器实测）。
- **API 20 及更早**的默认 500 上限行为（本机 SDK 只有 26.0.0，旧机/旧 API 未实测）。
- 官方文档为摘录引用：**本轮未重新联网核对原文**（网络受限），只核对了本机 d.ts 的行号与注释。
