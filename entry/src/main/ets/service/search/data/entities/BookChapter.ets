// Kotlin 源: app/src/main/java/io/legado/app/data/entities/BookChapter.kt（抽取版）
//
// 逐行对齐上游 getDisplayTitle / getFileName。
// 与上游的唯一差别：平台异常处理（正则超时 / 替换规则落库禁用）不在本层，异常直接抛出；
// 上游 `displayTitle.replace(item.regex, item.replacement)` 的"替换全部"语义由 replaceRegexAll 承载。

import { ReplaceRule } from "./ReplaceRule";
import { ChineseUtils } from "../../../../utils/ChineseUtils";
import { md5Encode16 } from "../../../../utils/MD5Utils";
import { isNotBlank, replaceLiteralAll, replaceRegexAll } from "../../../../utils/RegexDeadlineSequence";

/** 上游 AppPattern.rnRegex = Regex("[\\r\\n]") */
const RN_PATTERN: string = "[\\r\\n]";

function pad5(value: number): string {
  const text: string = value.toString();
  if (text.length >= 5) {
    return text;
  }
  return "00000".substring(text.length) + text;
}

export class BookChapter {
  url: string;
  title: string;
  isVolume: boolean;
  bookUrl: string;
  index: number;

  constructor(
    url: string = "",
    title: string = "",
    isVolume: boolean = false,
    bookUrl: string = "",
    index: number = 0,
  ) {
    this.url = url;
    this.title = title;
    this.isVolume = isVolume;
    this.bookUrl = bookUrl;
    this.index = index;
  }

  getDisplayTitle(
    replaceRules: ReplaceRule[] | null = null,
    useReplace: boolean = true,
    chineseConvert: boolean = true,
    chineseConverterType: number = 0,
  ): string {
    let displayTitle: string = replaceRegexAll(this.title, RN_PATTERN, "");
    if (chineseConvert) {
      if (chineseConverterType === 1) {
        displayTitle = ChineseUtils.t2s(displayTitle);
      } else if (chineseConverterType === 2) {
        displayTitle = ChineseUtils.s2t(displayTitle);
      }
    }
    if (useReplace && replaceRules !== null) {
      for (const item of replaceRules) {
        if (item.pattern.length > 0) {
          const mDisplayTitle: string = item.isRegex
            ? replaceRegexAll(displayTitle, item.pattern, item.replacement)
            : replaceLiteralAll(displayTitle, item.pattern, item.replacement);
          if (isNotBlank(mDisplayTitle)) {
            displayTitle = mDisplayTitle;
          }
        }
      }
    }
    return displayTitle;
  }

  getFileName(suffix: string = "nb"): string {
    return pad5(this.index) + "-" + md5Encode16(this.title) + "." + suffix;
  }
}
