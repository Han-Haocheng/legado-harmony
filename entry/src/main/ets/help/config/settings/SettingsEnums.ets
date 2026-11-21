/**
 * 设置实体里用到的枚举，逐项转写上游定义。
 *
 * 上游这些枚举都以字符串存盘（storedValue / storageValue / value），
 * 鸿蒙端字段类型统一用 string（存的就是那个字符串），枚举类只提供取值常量与 fromXxx 归一化，
 * 语义（含旧值兼容映射，如 mochi -> miuix、aosp -> scale）与上游逐行一致。
 */

/** 上游 domain/model/settings/AppShellSettings.kt 的 NavigationAnimationStyle */
export class NavigationAnimationStyle {
  static readonly Default: string = 'default';
  static readonly Miuix: string = 'miuix';
  static readonly Scale: string = 'scale';

  /** 上游 fromStoredValue：mochi -> Miuix、aosp -> Scale，其余按 storedValue 匹配，缺省 Default */
  static fromStoredValue(value: string | null): string {
    if (value === 'mochi') {
      return NavigationAnimationStyle.Miuix;
    }
    if (value === 'aosp') {
      return NavigationAnimationStyle.Scale;
    }
    if (value === NavigationAnimationStyle.Default
      || value === NavigationAnimationStyle.Miuix
      || value === NavigationAnimationStyle.Scale) {
      return value;
    }
    return NavigationAnimationStyle.Default;
  }
}

/** 上游 domain/model/settings/AppShellSettings.kt 的 TextAnimationLevel */
export class TextAnimationLevel {
  static readonly Slide: string = 'slide';
  static readonly Off: string = 'off';
  static readonly Subtle: string = 'subtle';
  static readonly Standard: string = 'standard';
  static readonly Strong: string = 'strong';

  /** 上游 fromStoredValue：entries.firstOrNull { storedValue == value } ?: Slide */
  static fromStoredValue(value: string | null): string {
    const values: string[] = [
      TextAnimationLevel.Slide,
      TextAnimationLevel.Off,
      TextAnimationLevel.Subtle,
      TextAnimationLevel.Standard,
      TextAnimationLevel.Strong,
    ];
    for (const item of values) {
      if (item === value) {
        return item;
      }
    }
    return TextAnimationLevel.Slide;
  }
}

/** 上游 domain/model/manga/MangaExportFormat.kt */
export class MangaExportFormat {
  static readonly Folder: string = 'folder';
  static readonly Cbz: string = 'cbz';

  /** 上游 fromValue：entries.firstOrNull { value == value } ?: Cbz */
  static fromValue(value: string | null): string {
    if (value === MangaExportFormat.Folder) {
      return MangaExportFormat.Folder;
    }
    return MangaExportFormat.Cbz;
  }
}

/** 上游 domain/model/settings/ReadAloudSettings.kt 的 ReadAloudContentSplitMode */
export class ReadAloudContentSplitMode {
  static readonly Default: string = 'default';
  static readonly Paragraph: string = 'paragraph';
  static readonly Page: string = 'page';
  static readonly Symbols: string = 'symbols';

  /** 上游 fromStorage：entries.firstOrNull { storageValue == value } ?: Default */
  static fromStorage(value: string): string {
    const values: string[] = [
      ReadAloudContentSplitMode.Default,
      ReadAloudContentSplitMode.Paragraph,
      ReadAloudContentSplitMode.Page,
      ReadAloudContentSplitMode.Symbols,
    ];
    for (const item of values) {
      if (item === value) {
        return item;
      }
    }
    return ReadAloudContentSplitMode.Default;
  }

  /** 上游 allowsRoleSplits：按符号划分时允许单元内再切角色片段；Default / Symbols 为 true */
  static allowsRoleSplits(value: string): boolean {
    return value === ReadAloudContentSplitMode.Default || value === ReadAloudContentSplitMode.Symbols;
  }
}

/** 上游 domain/model/settings/ReadAloudSettings.kt 的 ReadAloudTimerMode */
export class ReadAloudTimerMode {
  static readonly Minute: string = 'minute';
  static readonly Chapter: string = 'chapter';

  /** 上游 fromStorage：entries.firstOrNull { storageValue == value } ?: Minute */
  static fromStorage(value: string): string {
    return value === ReadAloudTimerMode.Chapter ? ReadAloudTimerMode.Chapter : ReadAloudTimerMode.Minute;
  }
}

/**
 * 上游 domain/model/PrivateAccess.kt 的 PrivateUnlockScope。
 * 该枚举没有 storedValue：上游存的是 enum.name（EveryTime / AppSession / UntilBackground）。
 */
export class PrivateUnlockScope {
  static readonly EveryTime: string = 'EveryTime';
  static readonly AppSession: string = 'AppSession';
  static readonly UntilBackground: string = 'UntilBackground';

  /** 上游读取：entries.firstOrNull { it.name == stored } ?: AppSession */
  static fromStoredName(value: string | null): string {
    if (value === PrivateUnlockScope.EveryTime
      || value === PrivateUnlockScope.AppSession
      || value === PrivateUnlockScope.UntilBackground) {
      return value;
    }
    return PrivateUnlockScope.AppSession;
  }
}

/** 上游 domain/model/AiModels.kt 的 AiReasoningLevel（storageValue = name.lowercase()） */
export class AiReasoningLevel {
  static readonly OFF: string = 'off';
  static readonly AUTO: string = 'auto';
  static readonly LOW: string = 'low';
  static readonly MEDIUM: string = 'medium';
  static readonly HIGH: string = 'high';
  static readonly XHIGH: string = 'xhigh';
  static readonly MAX: string = 'max';

  /** 上游 fromStorage(value, default)：entries.firstOrNull { storageValue == value } ?: default */
  static fromStorage(value: string | null, defaultValue: string): string {
    const values: string[] = [
      AiReasoningLevel.OFF,
      AiReasoningLevel.AUTO,
      AiReasoningLevel.LOW,
      AiReasoningLevel.MEDIUM,
      AiReasoningLevel.HIGH,
      AiReasoningLevel.XHIGH,
      AiReasoningLevel.MAX,
    ];
    for (const item of values) {
      if (item === value) {
        return item;
      }
    }
    return defaultValue;
  }
}
