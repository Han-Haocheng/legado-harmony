/**
 * 页眉 / 页脚信息类型常量（逻辑层 1:1）。上游：app/src/main/java/io/legado/app/constant/ReadTipType.kt（36 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游是 `object ReadTipType` + 21 个 `const val`（0..20）；`@Suppress("ConstPropertyName")` 与注释不落，
 * 按本仓 constant/* 惯例落成类 + static readonly（见 constant/BookSourceType.ets）。
 * 同 PR 收口：help/config/ReadBookConfig.ets 内联的 ReadTipType 类（原 :6-32）删除，统一引用本文件。
 */
export class ReadTipType {
  /** 上游 ReadTipType.tipNone = 0 */
  static readonly tipNone: number = 0;
  /** 上游 ReadTipType.tipChapterTitle = 1 */
  static readonly tipChapterTitle: number = 1;
  /** 上游 ReadTipType.tipTime = 2 */
  static readonly tipTime: number = 2;
  /** 上游 ReadTipType.tipBattery = 3 */
  static readonly tipBattery: number = 3;
  /** 上游 ReadTipType.tipPage = 4 */
  static readonly tipPage: number = 4;
  /** 上游 ReadTipType.tipTotalProgress = 5 */
  static readonly tipTotalProgress: number = 5;
  /** 上游 ReadTipType.tipPageAndTotal = 6 */
  static readonly tipPageAndTotal: number = 6;
  /** 上游 ReadTipType.tipBookName = 7 */
  static readonly tipBookName: number = 7;
  /** 上游 ReadTipType.tipTimeBattery = 8 */
  static readonly tipTimeBattery: number = 8;
  /** 上游 ReadTipType.tipTimeBatteryPercentage = 9 */
  static readonly tipTimeBatteryPercentage: number = 9;
  /** 上游 ReadTipType.tipBatteryPercentage = 10 */
  static readonly tipBatteryPercentage: number = 10;
  /** 上游 ReadTipType.tipTotalProgress1 = 11 */
  static readonly tipTotalProgress1: number = 11;
  /** 上游 ReadTipType.tipChapterTitleArrow = 12 */
  static readonly tipChapterTitleArrow: number = 12;
  /** 上游 ReadTipType.tipBatteryInside = 13 */
  static readonly tipBatteryInside: number = 13;
  /** 上游 ReadTipType.tipBatteryIcon = 14 */
  static readonly tipBatteryIcon: number = 14;
  /** 上游 ReadTipType.tipBatteryClassic = 15 */
  static readonly tipBatteryClassic: number = 15;
  /** 上游 ReadTipType.tipTimeBatteryClassic = 16 */
  static readonly tipTimeBatteryClassic: number = 16;
  /** 上游 ReadTipType.tipChapterTitleArrowClassic = 17 */
  static readonly tipChapterTitleArrowClassic: number = 17;
  /** 上游 ReadTipType.tipCustom = 18 */
  static readonly tipCustom: number = 18;
  /** 上游 ReadTipType.tipWholeBookPage = 19 */
  static readonly tipWholeBookPage: number = 19;
  /** 上游 ReadTipType.tipWholeBookPageAndProgress = 20 */
  static readonly tipWholeBookPageAndProgress: number = 20;
}
