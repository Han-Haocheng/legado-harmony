/**
 * 阅读排版配置列表的对外投影，转写上游 domain/model/settings/ReadStyleState.kt（42 行）。
 *
 * 上游排版底座 ReadBookConfig.Config 是可变全局、无 flow，本状态只投影
 * items / selectedIndex / shareLayout / revision 四项。revision 的意义（上游注释原样保留）：
 * 没有它时"只改字号/行距/下划线"这类变更不会让 data class 相等性变化，
 * StateFlow 会把发射当重复值丢掉，订阅方永远收不到通知。
 */

/** 上游 @Stable data class ReadStyleItem */
export class ReadStyleItem {
  id: string = '';
  name: string = '';
  bgType: number = 0;
  bgValue: string = '';
  bgTypeNight: number = 0;
  bgValueNight: string = '';
  bgTypeEInk: number = 0;
  bgValueEInk: string = '';
  textColor: number = 0;
  textColorNight: number = 0;
  textColorEInk: number = 0;
}

/**
 * 列表前这么多份是内置预设：不可删、不可拖、不可插到它们前面
 * （applyPreset(index) 按这些下标取数据，配置缺斤少两时也靠它们补齐）。
 */
export const READ_STYLE_PRESET_COUNT: number = 5;

export class ReadStyleState {
  items: ReadStyleItem[] = [];
  selectedIndex: number = 0;
  shareLayout: boolean = false;
  /** 排版配置的变更序号，每次发布递增。 */
  revision: number = 0;

  /** 上游 data class copy() */
  clone(): ReadStyleState {
    const copy: ReadStyleState = new ReadStyleState();
    copy.items = this.items.slice();
    copy.selectedIndex = this.selectedIndex;
    copy.shareLayout = this.shareLayout;
    copy.revision = this.revision;
    return copy;
  }
}
