// case 替身：DefaultData.themeConfigs 的 4 份预设（与上游 assets/defaultData/themeConfig.json 逐字段一致）
import { ThemeConfigStoreConfig } from './config/ThemeConfigStoreConfig.ts';

export class DefaultData {
  static themeConfigs(): ThemeConfigStoreConfig[] {
    return [
      new ThemeConfigStoreConfig('默认', false, '#795548', '#E53935', '#F5F5F5', '#EEEEEE', null, 0),
      new ThemeConfigStoreConfig('典雅蓝', false, '#03A9F4', '#AD1457', '#F5F5F5', '#EEEEEE', null, 0),
      new ThemeConfigStoreConfig('黑白', true, '#303030', '#E0E0E0', '#424242', '#424242', null, 0),
      new ThemeConfigStoreConfig('A屏黑', true, '#000000', '#FFFFFF', '#000000', '#000000', null, 0)
    ];
  }
}