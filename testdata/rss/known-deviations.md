# 跨模块已知差异（W8 发现，未在本域修复）

## 1. `service/source/engine/Utils.getAbsoluteURL(base, '')` 与上游不一致

- 上游 `app/src/main/java/io/legado/app/utils/NetworkUtils.kt`：`getAbsoluteURL` 最终走 `java.net.URL(base, relativePath)`。
  JDK 探针（`work/UrlProbe.kt`）：

  ```
  a=https://example.com/list      # URL(URL("https://example.com/list"), "")
  b=https://example.com/post/1.html
  c=https://example.com/list      # URL(URL("https://example.com/list"), " ")
  ```

- 本端 `harmony/entry/src/main/ets/service/source/engine/Utils.ets` 的 `resolveUrl`：相对地址为空时按
  「取 base 目录 + 空 path」处理，返回 `https://example.com/`（丢掉了 base 的路径段）。
- 影响面：任何 `getString(..., isUrl=true)` / `getString(ruleList, isUrl=true)` 的空结果（RSS 的 `ruleLink`
  取不到时 `rssArticle.link` 应为源地址，实际变成源地址的 origin；书源链路的规则型 URL 有同样风险）。
- RSS 侧复现：`fixtures/edge-list.html` 第三条 item 不加 href 时，
  Kotlin golden：`link=https://example.com/list`；ArkTS 重放：`link=https://example.com/`。
  其余字段完全一致。为不把他人模块的缺陷算进本模块保真度，golden 生成后该 item 已改成了根相对地址；
  缺陷本身按上面命令可随时复现。
- 建议修复（在 `Utils.ets`，属其他域，W8 未改）：`resolveUrl` 在 `rel` 为空串（或仅空白）时直接返回 `base`。
