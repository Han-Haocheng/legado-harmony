import { HdsTabs, HdsTabsController, HdsTabsFloatingStyle, SystemMaterialParams, hdsMaterial } from '@kit.UIDesignKit';
import deviceInfo from '@ohos.deviceInfo';

/**
 * FloatingTabBar（#183 官方悬浮形态重写 2026-12-13，worktree bar-float-v3）：
 * 悬浮胶囊观感全部由 HdsTabs 官方 barFloatingStyle 默认规格承载，本模块不自管
 * Stack 垫层、不算避让、不自造样式数字。
 *
 * #183 round-2 复测（3.26.57）症状「底栏无边框、背板不透明、通栏白条」的根因：
 * 本模块曾把 barFloatingStyle 写成条件构造——材质开关关闭时传空对象，官方语义
 * 「设置 undefined 时取消悬浮样式恢复默认样式」（ts-container-tabs barFloatingStyle），
 * 于是悬浮胶囊形态整体消失，只剩平铺 bar 背板（HdsTabs barBackgroundStyle 默认
 * STANDARD+MATERIAL 毛玻璃，默认带上边 1px 分割线与渐变蒙层，视觉即「通栏白条」）。
 * HdsTabsFloatingStyle 只有 barWidth/barSideMargin/barBottomMargin/gradientMask/
 * miniBar/lightColor/barOpacity/systemMaterialEffect 等字段，没有圆角与描边字段
 * （HdsTabsFloatingStyle_2 全字段核对）——胶囊圆角、描边、材质、断点宽度（4 页签
 * 上限 328vp、sideMargin 16/24/32vp 分档）都是官方组件内部固定规格，唯一正确形态
 * = 常态传 barFloatingStyle 默认对象（本模块现行为），材质开关只增删
 * systemMaterialEffect 字段（IMMERSIVE 光感），永不取消悬浮形态。
 *
 * 官方悬浮形态三约束（OpenViking 资源库 ui-design-hds-tabs-bar-floating/约束条件）：
 * barPosition=BarPosition.End + vertical=false + barOverlap=true，本组件固定满足。
 */

/**
 * ShellScroller（壳 v2，2026-12-13）：页签内容滚动容器的共享 Scroller。
 * 官方滚动联动通道 = HdsTabsController.bindScroller(index, scroller)（hdsBaseComponent.d.ets:5819，
 * @since 6.0.0(20)）；滚动场景的底栏收起/恢复动画由 HDS 内部按滚动触发（d.ets:5853/5862
 * applyHideAnimation/applyShowAnimation，@since 6.1.0(23)，SCROLL_ANIMATION=滚动场景触发）。
 * 页面侧接线约定（一行）：List({ scroller: ShellScroller.scroller })——各页签内容 List 使用
 * 本单例即全链路生效；未接线时联动不生效（官方通道需要滚动容器引用，本模块不算偏移、
 * 不判坐标，遵守禁坐标计算纪律）。
 */
export class ShellScroller {
  static readonly scroller: Scroller = new Scroller();
}

/**
 * 沉浸光感材质三条件（任务书口径：supported()+isEnabled()+material!==None 三者 AND）：
 * supported = 设备支持（hdsMaterial.getSystemMaterialTypes 含 IMMERSIVE，hdsMaterial.d.ets:108，
 * @since 6.1.0(23)；API<23 桶不支持，回 false）；isEnabled = 设置键 shellImmersiveMaterial
 * （PersistentStorage，pages/Index.ets 注册）；material!==None = 仅开启时传 IMMERSIVE，
 * 关闭时不传字段（默认 NONE）。材质只在官方合法位置生效：NavDestination 标题栏
 * （systemMaterialEffect）与 barOverlap 底部 TabBar（HdsTabsFloatingStyle.systemMaterialEffect）。
 */
export function shellMaterialSupported(): boolean {
  try {
    if (deviceInfo.sdkApiVersion < 23) {
      return false;
    }
    return hdsMaterial.getSystemMaterialTypes().includes(hdsMaterial.MaterialType.IMMERSIVE);
  } catch (err) {
    return false;
  }
}

/** 开启且设备支持时返回 IMMERSIVE 材质参数，否则 undefined（=不传，NONE 默认，官方默认背板回落） */
export function shellMaterialEffect(enabled: boolean): SystemMaterialParams | undefined {
  if (!enabled || !shellMaterialSupported()) {
    return undefined;
  }
  const params: SystemMaterialParams = {};
  params.materialType = hdsMaterial.MaterialType.IMMERSIVE;
  params.materialLevel = hdsMaterial.MaterialLevel.ADAPTIVE;
  return params;
}

@Component
export struct FloatingTabBar {
  /** 页签内容（TabContent 列表，调用方经 Builder 传入） */
  @BuilderParam tabs: () => void = emptyTabs;
  /** 当前页签（受控：状态归调用方，模块经 onIndexChange 上抛变更） */
  @Prop index: number = 0;
  /** 页签切换回调 */
  onIndexChange: (index: number) => void = (_index: number): void => {};
  /** 沉浸光感开关（设置键 shellImmersiveMaterial，pages/Index.ets 注册 PersistentStorage） */
  @Prop materialEnabled: boolean = false;
  /** 页签数（>0 时逐页签绑定滚动联动：bindScroller 的 index 参数按 TabBar 位置逐一绑定） */
  @Prop tabCount: number = 0;
  /** 官方 HdsTabs 控制器：滚动联动（bindScroller）的载体 */
  private controller: HdsTabsController = new HdsTabsController();
  private bound: boolean = false;

  aboutToAppear(): void {
    this.tryBindScroller();
  }

  /** 官方滚动联动绑定：控制器未挂载时调用可能失败，失败不标记成功，首次交互重试；
   * tabCount>0 时对每个页签位置逐一绑定（同一共享 Scroller，四个 TabContent 同源） */
  private tryBindScroller(): void {
    if (this.bound) {
      return;
    }
    try {
      if (this.tabCount > 0) {
        for (let i: number = 0; i < this.tabCount; i++) {
          this.controller.bindScroller(i, ShellScroller.scroller);
        }
      } else {
        this.controller.bindScroller(0, ShellScroller.scroller);
      }
      this.bound = true;
    } catch (err) {
      this.bound = false;
    }
  }

  /**
   * 悬浮样式（#183 官方形态重写）：常态返回默认悬浮对象——悬浮形态永不取消
   * （官方「设置 undefined 时取消悬浮样式」语义的反向运用，round-2 根因）；
   * 材质开关关闭时字段留空 = 官方默认背板（含 1px 分割线与渐变蒙层的系统规格），
   * 开启且设备支持时增挂 systemMaterialEffect IMMERSIVE。宽度/边距/蒙层等
   * 全部走官方默认，不自造数值。
   */
  private floatingStyle(): HdsTabsFloatingStyle {
    const style: HdsTabsFloatingStyle = {};
    const material: SystemMaterialParams | undefined = shellMaterialEffect(this.materialEnabled);
    if (material !== undefined) {
      style.systemMaterialEffect = material;
    }
    return style;
  }

  build() {
    HdsTabs({ barPosition: BarPosition.End, index: this.index, controller: this.controller }) {
      this.tabs()
    }
    // #183 点按穿透修复（2026-12-13 round-4）：悬浮 bar 层 hitTestBehavior=Transparent
    // （#223 dumpLayout 取证）=「自身与子节点响应、不阻塞兄弟」（enums.d.ts HitTestMode
    // Transparent 注释原文），bar 与 TabContent 是 HdsTabs 内部 Stack 的重叠兄弟节点，
    // Transparent 即放行下层内容命中——点 bar 动作落到下层内容。根层显式设官方
    // HitTestMode.Default（「自身与子节点响应、阻塞兄弟」，同枚举 Default 注释原文）：
    // 按 Stack 重叠命中官方语义（触摸测试控制.md：上层未设 Transparent 时默认只测
    // 最上层节点），bar 子项页签命中在前不受影响（子节点响应不回退），兄弟内容层
    // 被根层 Default 阻断，穿透消失。命中仲裁全部走官方 hitTestBehavior 语义，
    // 无垫层/禁带/自算（#192/#207 教训）。官方胶囊视觉（#228）不动。
    .hitTestBehavior(HitTestMode.Default)
    .vertical(false)
    .barMode(BarMode.Fixed)
    .barHeight('auto')
    .scrollable(true)
    .animationDuration(200)
    .onChange((index: number): void => {
      this.tryBindScroller();
      this.onIndexChange(index);
    })
    .barOverlap(true)
    .barFloatingStyle(this.floatingStyle())
    .width('100%')
    .height('100%')
  }
}

@Builder
function emptyTabs() {
}
