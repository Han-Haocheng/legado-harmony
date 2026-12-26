import { HdsTabs, HdsTabsController, HdsTabsFloatingStyle, SystemMaterialParams, hdsMaterial } from '@kit.UIDesignKit';
import deviceInfo from '@ohos.deviceInfo';
import { HosSizes } from '../theme/HosTokens';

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
 * = 常态传 barFloatingStyle 默认对象（本模块现行为）。
 *
 * #183 round-5 复测（2026-12-13）「悬浮bar是透明的？应该是白色半透明的沉浸光效」：
 * 悬浮形态的胶囊背板 = systemMaterialEffect 沉浸光感材质（ux-design/bottomtab
 * 「如何使用_1」：悬浮式底部页签适配沉浸光感材质的样式）；#228 把材质挂在设置开关
 * shellImmersiveMaterial（PersistentStorage 默认 false）上，关态胶囊无背板呈透明。
 * 修复：bar 材质默认启用（官方示例同参 IMMERSIVE/ADAPTIVE，ui-design-hdstabs
 * 「页签栏悬浮样式」示例/capabilities「开发步骤」），与外观开关解耦——开关收窄为
 * 标题栏沉浸光效（pages/Index.ets 消费 shellMaterialEffect(enabled) 不变，本文件
 * 禁碰不改其默认）；设备不支持（getSystemMaterialTypes 无 IMMERSIVE）时不传字段，
 * C 类登记见 PORTING round-5。带内点按拦截遮罩 = FloatingBarHitShield（MainShell
 * tabContents 内容流末尾挂载，用户授权「在下方叠一层透明的拦截遮罩」）。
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
 * 沉浸光感材质支持判定（supported 条件）：hdsMaterial.getSystemMaterialTypes 含 IMMERSIVE
 * （hdsMaterial.d.ets:108，@since 6.1.0(23)；API<23 桶不支持，回 false）。材质只在官方
 * 合法位置生效：NavDestination 标题栏（systemMaterialEffect）与 barOverlap 底部 TabBar
 * （HdsTabsFloatingStyle.systemMaterialEffect）。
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

/** 开启且设备支持时返回 IMMERSIVE 材质参数，否则 undefined（=不传，NONE 默认）。
 * 消费方：pages/Index.ets（标题栏沉浸光效，随设置键 shellImmersiveMaterial 开关） */
export function shellMaterialEffect(enabled: boolean): SystemMaterialParams | undefined {
  if (!enabled || !shellMaterialSupported()) {
    return undefined;
  }
  return barMaterialEffect();
}

/**
 * bar 材质（round-5，2026-12-13）：设备支持即启用官方默认沉浸光感（IMMERSIVE/ADAPTIVE，
 * 官方示例同参），与外观开关 shellImmersiveMaterial 解耦——官方悬浮形态的白半透明胶囊
 * 是其默认观感（用户复测口径），开关收窄为标题栏沉浸光效。设备不支持时 undefined
 * （=不传字段，回官方默认背板；C 类登记见 PORTING round-5）。
 */
export function barMaterialEffect(): SystemMaterialParams | undefined {
  if (!shellMaterialSupported()) {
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
  /** 页签数（>0 时逐页签绑定滚动联动：bindScroller 的 index 参数按 TabBar 位置逐一绑定） */
  @Prop tabCount: number = 0;
  /** 官方 HdsTabs 控制器：滚动联动（bindScroller）的载体 */
  private controller: HdsTabsController = new HdsTabsController();
  private bound: boolean = false;

  aboutToAppear(): void {
    this.tryBindScroller();
  }

  /**
   * #54 B 桶：`bindScroller` 的官方对偶是 `unbindScroller`（hdsBaseComponent.d.ets:5825 绑定 /
   * :5835 解绑，:5823 原文「@see unbindScroller should be called afterwards to unbind scroller」）。
   * 销毁时解绑，避免共享 ShellScroller 继续持有已销毁的控制器；判定与 `tryBindScroller` 的 `bound` 同源。
   */
  aboutToDisappear(): void {
    if (!this.bound) {
      return;
    }
    this.bound = false;
    this.controller.unbindScroller(ShellScroller.scroller);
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
   * 悬浮样式（round-5）：常态返回默认悬浮对象——悬浮形态永不取消（round-2 根因反向
   * 运用）；bar 材质默认启用（barMaterialEffect，设备支持即挂 IMMERSIVE/ADAPTIVE 官方
   * 示例同参），不再随外观开关关掉。宽度/边距/蒙层等全部走官方默认，不自造数值。
   */
  private floatingStyle(): HdsTabsFloatingStyle {
    const style: HdsTabsFloatingStyle = {};
    const material: SystemMaterialParams | undefined = barMaterialEffect();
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
    // 被根层 Default 阻断，穿透消失。round-5：Default 只覆盖胶囊自身几何，带内（胶囊
    // 两侧与下方）由 FloatingBarHitShield 拦截（用户授权，见该文件头）。
    .hitTestBehavior(HitTestMode.Default)
    .vertical(false)
    .barMode(BarMode.Fixed)
    // issue #291：悬浮样式下 barHeight 必须显式数值——'auto' 会解析为 0（按键穿透+材质不渲染）。
    // 56vp = 官方 HdsTabs barHeight 默认值档位（悬浮样式），出处 ui-design-hdstabs barHeight.md；
    // 令牌 = HosSizes.bottomTabBar（ui-token-contract §2；#306 P3 与平铺档 bottomTabBarFlat 同源分档）。
    .barHeight(HosSizes.bottomTabBar)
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
