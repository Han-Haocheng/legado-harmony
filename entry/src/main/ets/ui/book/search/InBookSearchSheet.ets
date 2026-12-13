/**
 * 书内搜索面板：上游 `ui/book/read/ReadBookSearchBar.kt`（92 行）+ 搜索结果列表。
 *
 * 与上游一致的三点：
 *  - 关键词在结果摘要里高亮（上游 getContentAnnotatedString 用 AnnotatedString 标色）；
 *  - 结果按章节顺序列出，点一条跳转到该章的命中位置（回调带 chapterIndex / queryIndexInChapter）；
 *  - 顶部显示命中条数与「已达上限」提示。
 *
 * 平台差异：BookSearchService 一次返回全部命中（无流式进度），所以搜索期间只有不确定进度圈。
 * 宿主（阅读页）负责把本组件挂到 bindSheet 里；本组件不自己开弹层，便于复用与预览。
 */
import { ReadTheme } from '../../../common/Constants';
import { AppTheme, ThemeColors } from '../../../view/Theme';
import { SearchHit } from '../../../service/BookSearchService';
import { HosColors, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';

/** 高亮切分后的一段文本 */
class ResultSegment {
  readonly text: string;
  readonly matched: boolean;

  constructor(text: string, matched: boolean) {
    this.text = text;
    this.matched = matched;
  }
}

@Component
export struct InBookSearchSheet {
  @Prop keyword: string = '';
  @Prop committedKeyword: string = '';
  @Prop hits: SearchHit[] = [];
  @Prop searching: boolean = false;
  @Prop hitLimitReached: boolean = false;
  @Prop errorMessage: string = '';
  @Prop theme: number = ReadTheme.LIGHT;

  onKeywordChange: (value: string) => void = () => {};
  onSearch: () => void = () => {};
  onJump: (hit: SearchHit) => void = () => {};

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.theme);
  }

  /** 把命中摘要按关键词切成 普通/命中 两种片段（大小写不敏感，逐个出现位置切） */
  private segmentsOf(text: string, keyword: string): ResultSegment[] {
    const segments: ResultSegment[] = [];
    const key: string = keyword.toLowerCase();
    if (key.length === 0) {
      segments.push(new ResultSegment(text, false));
      return segments;
    }
    const lower: string = text.toLowerCase();
    let cursor: number = 0;
    let hit: number = lower.indexOf(key, cursor);
    while (hit >= 0) {
      if (hit > cursor) {
        segments.push(new ResultSegment(text.substring(cursor, hit), false));
      }
      segments.push(new ResultSegment(text.substring(hit, hit + key.length), true));
      cursor = hit + key.length;
      hit = lower.indexOf(key, cursor);
    }
    if (cursor < text.length) {
      segments.push(new ResultSegment(text.substring(cursor), false));
    }
    return segments;
  }

  @Builder
  highlightText(text: string) {
    Text() {
      ForEach(this.segmentsOf(text, this.committedKeyword), (segment: ResultSegment, index: number) => {
        Span(segment.text)
          .fontColor(segment.matched ? this.colors().accent : this.colors().text)
          .fontWeight(segment.matched ? FontWeight.Medium : FontWeight.Normal)
      }, (segment: ResultSegment, index: number) => index.toString() + segment.text)
    }
    .fontSize(HosType.body2)
    .maxLines(2)
    .textOverflow({ overflow: TextOverflow.Ellipsis })
    .width('100%')
  }

  build() {
    Column({ space: HosSpacing.md }) {
      Row({ space: HosSpacing.sm }) {
        TextInput({ text: this.keyword, placeholder: '搜索本书内容' })
          .layoutWeight(1)
          .constraintSize({ minHeight: 40 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().surface)
          .borderRadius(HosRadius.button)
          .padding({ left: 14, right: 14 })
          .onChange((value: string) => {
            this.onKeywordChange(value);
          })
          .onSubmit(() => {
            this.onSearch();
          })
        Button(this.searching ? '搜索中' : '搜索')
          .constraintSize({ minHeight: 40 })
          .fontSize(HosType.body2)
          .backgroundColor(this.colors().accent)
          .fontColor(HosColors.onEmphasize)
          .borderRadius(HosRadius.button)
          .enabled(!this.searching && this.keyword.length > 0)
          .onClick(() => {
            this.onSearch();
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.searching) {
        Row({ space: HosSpacing.sm }) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(this.colors().accent)
          Text('正在搜索…')
            .fontSize(HosType.body3)
            .fontColor(this.colors().subText)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      } else if (this.errorMessage.length > 0) {
        Text(this.errorMessage)
          .fontSize(HosType.body3)
          .fontColor(HosColors.warning)
          .width('100%')
      } else if (this.hits.length > 0) {
        Text('找到 ' + this.hits.length.toString() + ' 条'
          + (this.hitLimitReached ? '（已达上限，可缩小关键词）' : ''))
          .fontSize(HosType.body3)
          .fontColor(this.colors().subText)
          .width('100%')
      }

      List({ space: 0 }) {
        ForEach(this.hits, (hit: SearchHit, index: number) => {
          ListItem() {
            Column({ space: HosSpacing.xs }) {
              Text(hit.chapterTitle)
                .fontSize(HosType.body2)
                .fontColor(this.colors().accent)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
              this.highlightText(hit.resultText)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ top: 8, bottom: 8 })
            .accessibilityText(hit.chapterTitle + ' ' + hit.resultText)
            .onClick(() => {
              this.onJump(hit);
            })
          }
        }, (hit: SearchHit, index: number) => hit.chapterIndex.toString() + '-'
          + hit.queryIndexInChapter.toString() + '-' + index.toString())

        if (this.hits.length === 0 && !this.searching && this.committedKeyword.length > 0
          && this.errorMessage.length === 0) {
          ListItem() {
            Column({ space: HosSpacing.sm }) {
              Text('没有找到「' + this.committedKeyword + '」')
                .fontSize(HosType.body2)
                .fontColor(this.colors().text)
              Text('换个关键词，或确认该书正文已下载/可解析')
                .fontSize(HosType.body3)
                .fontColor(this.colors().subText)
            }
            .width('100%')
            .padding({ top: 40 })
            .alignItems(HorizontalAlign.Center)
          }
        }
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 12 })
    .backgroundColor(this.colors().background)
  }
}

// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

function previewHit(chapterIndex: number, chapterTitle: string, resultText: string): SearchHit {
  const hit: SearchHit = new SearchHit();
  hit.chapterIndex = chapterIndex;
  hit.chapterTitle = chapterTitle;
  hit.resultText = resultText;
  hit.queryIndexInChapter = 0;
  return hit;
}

@Preview({ title: 'InBookSearchSheet', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct PreviewInBookSearchSheet {
  private hits: SearchHit[] = [
    previewHit(0, '第一章 惊悚中的黎明', '……克苏鲁神秘复苏，诡秘在雾中若隐若现……'),
    previewHit(2, '第三章 愚者', '他翻开了那本诡秘之书……')
  ];

  build() {
    Column() {
      InBookSearchSheet({
        keyword: '诡秘',
        committedKeyword: '诡秘',
        hits: this.hits,
        searching: false,
        hitLimitReached: false,
        errorMessage: '',
        theme: ReadTheme.LIGHT,
        onKeywordChange: (value: string): void => {
        },
        onSearch: (): void => {
        },
        onJump: (hit: SearchHit): void => {
        }
      })
    }
  }
}
