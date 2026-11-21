import { ClickableSettingItem, InputSettingItem, SettingsGroup, SettingsPage, SliderSettingItem, SwitchSettingItem } from '../components/SettingItems';
import { SettingSpec } from '../search/SettingSpec';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { DownloadCacheSettings } from '../../../help/config/settings/DownloadCacheSettings';

/**
 * 下载与缓存设置页。
 * Kotlin 源: ui/config/downloadCacheConfig/DownloadCacheConfigScreen.kt + DownloadCacheConfigViewModel.kt
 *
 * 五段与上游一致：
 *   ① 无标题组：HTTP缓存（封面缓存 / 漫画缓存，右值 = 占用 MB，点击二次确认后清理）
 *   ② 标题「下载」：更新和搜索线程 / 书籍缓存下载线程 / 向后预下载 / 向前预下载（四个滑杆）
 *   ③ 标题「图片缓存」：图片绘制缓存 / 漫画保留数量（两个滑杆）
 *   ④ 标题「网络」：用户代理（输入）/ Cronet（开关）
 *   ⑤ 标题「其他设置」：清理缓存 / 压缩数据库 / 缓存维护
 *
 * 滑杆值域、默认值逐项抄上游：
 *   threadCount 1..256（默认 8）、cacheBookThreadCount 1..CacheBook.maxDownloadConcurrency（=8）、
 *   preDownloadNum 0..100（默认 10）、preDownloadNumPrev 0..100（默认 0）、
 *   bitmapCacheSize 1..2047（默认 32）、imageRetainNum 0..100（默认 10）。
 *
 * 未移植依赖（界面保留入口，动作处 TODO 并如实提示，不伪造结果）：
 *   - 封面缓存 / 漫画缓存大小与清理：上游 state.coverCacheSizeMb、CoverCacheService，
 *     鸿蒙端还没有封面缓存目录与 MB 统计；
 *   - 清理缓存（书籍+字体缓存）、压缩数据库：对应 BookCacheCleanupGateway / DatabaseMaintenanceGateway；
 *   - 缓存维护页：上游 onNavigateToMaintenance 的目标页。
 */
@Component
export struct DownloadCacheConfigScreen {
  onBack: () => void = () => {};
  @State private settings: DownloadCacheSettings = new DownloadCacheSettings();
  /** 上游 state.coverCacheSizeMb / mangaCacheSizeMb（缓存服务未移植前恒为 0） */
  @State private coverCacheSizeMb: number = 0;
  @State private mangaCacheSizeMb: number = 0;

  aboutToAppear(): void {
    this.settings = SettingsGateways.downloadCache.currentSettings;
  }

  private reload(): void {
    this.settings = SettingsGateways.downloadCache.currentSettings;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
  }

  /** 上游 AppAlertDialog(sure_del)：删除类操作先二次确认 */
  private confirmClear(title: string, action: () => void): void {
    const params: AlertDialogParamWithButtons = {
      title: title,
      message: '是否确认删除?',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '确认',
        action: () => {
          action();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  /** 上游 state.cache_size_mb：'%1$.1f MB' */
  private sizeText(mb: number): string {
    return mb.toFixed(1) + ' MB';
  }

  build() {
    SettingsPage({ title: '下载与缓存', onBack: () => { this.onBack(); } }) {
      SettingsGroup({ title: 'HTTP缓存' }) {
        ClickableSettingItem({
          title: '封面缓存',
          description: this.sizeText(this.coverCacheSizeMb),
          onClickAction: () => {
            this.confirmClear('封面缓存', () => {
              // TODO(封面缓存)：上游 DownloadCacheConfigIntent.ClearCoverCache -> 清封面缓存目录。
              this.toast('封面缓存清理尚未移植');
            });
          }
        })
        ClickableSettingItem({
          title: '漫画缓存',
          description: this.sizeText(this.mangaCacheSizeMb),
          onClickAction: () => {
            this.confirmClear('漫画缓存', () => {
              // TODO(漫画缓存)：上游 ClearMangaCache。
              this.toast('漫画缓存清理尚未移植');
            });
          }
        })
      }

      SettingsGroup({ title: '下载' }) {
        SliderSettingItem({
          title: '更新和搜索线程',
          description: '控制更新和搜索线程的并发数量。数值越高越不稳定',
          value: this.settings.threadCount,
          defaultValue: 8,
          min: 1,
          max: 256,
          step: 1,
          formatValue: (value: number): string => Math.round(value).toString(),
          onValueChange: (value: number) => {
            SettingsGateways.downloadCache.update((current: DownloadCacheSettings): DownloadCacheSettings => {
              const next: DownloadCacheSettings = current.clone();
              next.threadCount = Math.round(value);
              return next;
            });
            this.reload();
          }
        })
        SliderSettingItem({
          title: '书籍缓存下载线程',
          description: '控制离线缓存章节下载的并发数量。数值越高越不稳定',
          value: Math.min(Math.max(this.settings.cacheBookThreadCount, 1), 8),
          defaultValue: 8,
          min: 1,
          max: 8,
          step: 1,
          formatValue: (value: number): string => Math.round(value).toString(),
          onValueChange: (value: number) => {
            SettingsGateways.downloadCache.update((current: DownloadCacheSettings): DownloadCacheSettings => {
              const next: DownloadCacheSettings = current.clone();
              next.cacheBookThreadCount = Math.round(value);
              return next;
            });
            this.reload();
          }
        })
        SliderSettingItem({
          title: '向后预下载',
          description: '预先下载向后 ' + this.settings.preDownloadNum.toString() + ' 章正文',
          value: this.settings.preDownloadNum,
          defaultValue: 10,
          min: 0,
          max: 100,
          step: 1,
          formatValue: (value: number): string => Math.round(value).toString(),
          onValueChange: (value: number) => {
            SettingsGateways.downloadCache.update((current: DownloadCacheSettings): DownloadCacheSettings => {
              const next: DownloadCacheSettings = current.clone();
              next.preDownloadNum = Math.round(value);
              return next;
            });
            this.reload();
          }
        })
        SliderSettingItem({
          title: '向前预下载',
          description: '预先下载向前 ' + this.settings.preDownloadNumPrev.toString() + ' 章正文',
          value: this.settings.preDownloadNumPrev,
          defaultValue: 0,
          min: 0,
          max: 100,
          step: 1,
          formatValue: (value: number): string => Math.round(value).toString(),
          onValueChange: (value: number) => {
            SettingsGateways.downloadCache.update((current: DownloadCacheSettings): DownloadCacheSettings => {
              const next: DownloadCacheSettings = current.clone();
              next.preDownloadNumPrev = Math.round(value);
              return next;
            });
            this.reload();
          }
        })
      }

      SettingsGroup({ title: '图片缓存' }) {
        SliderSettingItem({
          title: '图片绘制缓存',
          description: '当前最大缓存 ' + this.settings.bitmapCacheSize.toString() + ' MB',
          value: this.settings.bitmapCacheSize,
          defaultValue: 32,
          min: 1,
          max: 2047,
          step: 1,
          formatValue: (value: number): string => Math.round(value).toString(),
          onValueChange: (value: number) => {
            SettingsGateways.downloadCache.update((current: DownloadCacheSettings): DownloadCacheSettings => {
              const next: DownloadCacheSettings = current.clone();
              next.bitmapCacheSize = Math.round(value);
              return next;
            });
            this.reload();
          }
        })
        SliderSettingItem({
          title: '漫画保留数量',
          description: '保留已读章节数量 ' + this.settings.imageRetainNum.toString(),
          value: this.settings.imageRetainNum,
          defaultValue: 10,
          min: 0,
          max: 100,
          step: 1,
          formatValue: (value: number): string => Math.round(value).toString(),
          onValueChange: (value: number) => {
            SettingsGateways.downloadCache.update((current: DownloadCacheSettings): DownloadCacheSettings => {
              const next: DownloadCacheSettings = current.clone();
              next.imageRetainNum = Math.round(value);
              return next;
            });
            this.reload();
          }
        })
      }

      SettingsGroup({ title: '网络' }) {
        InputSettingItem({
          title: '用户代理',
          value: this.settings.userAgent,
          numeric: false,
          onConfirm: (value: string) => {
            SettingsGateways.downloadCache.update((current: DownloadCacheSettings): DownloadCacheSettings => {
              const next: DownloadCacheSettings = current.clone();
              next.userAgent = value;
              return next;
            });
            this.reload();
          }
        })
        SwitchSettingItem({
          title: 'Cronet',
          description: '使用 Cronet 网络组件',
          checked: this.settings.cronetEnabled,
          onCheckedChange: (value: boolean) => {
            SettingsGateways.downloadCache.update((current: DownloadCacheSettings): DownloadCacheSettings => {
              const next: DownloadCacheSettings = current.clone();
              next.cronetEnabled = value;
              return next;
            });
            this.reload();
          }
        })
      }

      SettingsGroup({ title: '其他设置' }) {
        ClickableSettingItem({
          title: '清理缓存',
          description: '清除已下载书籍和字体缓存',
          onClickAction: () => {
            this.confirmClear('清理缓存', () => {
              // TODO(BookCacheCleanupGateway)：上游清除已下载书籍与字体缓存。
              this.toast('缓存清理尚未移植');
            });
          }
        })
        ClickableSettingItem({
          title: '压缩数据库',
          description: '减小数据库文件的大小',
          onClickAction: () => {
            this.confirmClear('压缩数据库', () => {
              // TODO(DatabaseMaintenanceGateway)：上游 VACUUM。
              this.toast('数据库压缩尚未移植');
            });
          }
        })
        ClickableSettingItem({
          title: '缓存维护',
          description: '清理孤立章节缓存，重算缺失字数',
          onClickAction: () => {
            // TODO(缓存维护页)：上游 onNavigateToMaintenance 目标页未移植。
            this.toast('缓存维护页尚未移植');
          }
        })
      }
    }
  }
}

/** 本页设置项清单（搜索索引的唯一来源：新增/删除设置项必须同步这里，否则搜不到） */
export const DOWNLOAD_CACHE_SETTING_SPECS: SettingSpec[] = [
  new SettingSpec('download.cover_cache', '封面缓存', 'HTTP缓存', ''),
  new SettingSpec('download.manga_cache', '漫画缓存', 'HTTP缓存', ''),
  new SettingSpec('download.threads_num_title', '更新和搜索线程', '下载', '控制更新和搜索线程的并发数量。数值越高越不稳定'),
  new SettingSpec('download.cache_book_threads_num_title', '书籍缓存下载线程', '下载', '控制离线缓存章节下载的并发数量。数值越高越不稳定'),
  new SettingSpec('download.pre_download', '向后预下载', '下载', ''),
  new SettingSpec('download.pre_download_prev', '向前预下载', '下载', ''),
  new SettingSpec('download.bitmap_cache_size', '图片绘制缓存', '图片缓存', ''),
  new SettingSpec('download.image_retain_number', '漫画保留数量', '图片缓存', ''),
  new SettingSpec('download.user_agent', '用户代理', '网络', ''),
  new SettingSpec('download.clear_cache', '清理缓存', '高级', '清除已下载书籍和字体缓存'),
  new SettingSpec('download.shrink_database', '压缩数据库', '高级', '减小数据库文件的大小'),
  new SettingSpec('download.cache_maintenance_title', '缓存维护', '高级', '清理孤立章节缓存，重算缺失字数'),
];
