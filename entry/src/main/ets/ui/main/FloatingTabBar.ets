import { HdsTabs, HdsTabsController, HdsTabsFloatingStyle, SystemMaterialParams, hdsMaterial } from '@kit.UIDesignKit';
import deviceInfo from '@ohos.deviceInfo';
import { HosSizes } from '../theme/HosTokens';

/**
 * FloatingTabBar（#199 重写，2026-12-13）：悬浮胶囊底栏独立模块。
 * 壳 v2 增量（2026-12-13 UI 设计指令 2/3）：官方滚动联动（HdsTabsController.bindScroller）
 * 与沉浸光感材质（HdsTabsFloatingStyle.systemMaterialEffect，三条件 AND）。
 * 官方悬浮形态三约束（OpenViking 资源库 ui-design-hds-tabs-bar-floating/约束条件）：
 * barPosition=BarPosition.End + vertical=false + barOverlap=true。
 * 样式全部走 HdsTabs 组件官方默认：barFloatingStyle 传空对象（不设自定义边距/宽度）——
 * 宽度按窗口断点自适应计算（4 页签上限 328vp；平板建议 1.15 倍）、布局形式 A/B/C 按
 * 窗口断点自动选择（ux-design/bottomtab「悬浮式页签」_2/_4）；控件默认自带系统导航条
 * 避让，无需自算避让（ux-design/bottomtab「如何使用」_1）。
 * 本模块不写任何自造样式数字（#199 教训：自造 12vp margin/12vp 垫层均已删除）。
 * #183 复测 round-2（2026-12-13）：悬浮布局实测在位（dumpLayout TabBar 内缩 328vp
 * 档 + hitTestBehavior=Transparent），但视觉呈通栏实色——本模块曾设 barBackgroundColor
 * 实色背板盖住官方悬浮胶囊背板，改回不设 barBackgroundColor（HDS 悬浮样式自带背板）。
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

/** 开启且设备支持时返回 IMMERSIVE 材质参数，否则 undefined（=不传，NONE 默认，实色回落） */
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

  /** 悬浮样式：开启且设备支持时挂官方 IMMERSIVE 材质，否则空对象（实色背板由属性层提供） */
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

/**
 * FloatingBarInset：悬浮胶囊带内容让位占位（各 TabContent 通用一个组件，非逐页硬编码）。
 * barOverlap(true) 是官方悬浮形态约束（约束条件文档原文「使 TabBar 悬浮于 TabContent」），
 * TabContent 铺到胶囊后是该形态的结构事实；若胶囊带下留有可交互元素，页签点击会与内容
 * 双命中（#199）。官方悬浮式底部页签默认高度 56vp（ux-design/bottomtab「如何使用」_1
 * 「悬浮式底部页签默认高度为56vp」；「悬浮式页签」_1「高度统一为 56 vp」），各 TabContent
 * 内容流末尾让出同高全宽空白带：胶囊带下无可交互元素，双命中在结构上消失。
 * 占位不挂点击、不拦截事件（非垫层补丁，无 hitTest 数字层）。
 */
@Component
export struct FloatingBarInset {
  build() {
    Row()
      .width('100%')
      // 官方悬浮式默认高度 56vp（出处见上）；HosSizes.topBarHeight 同为 56vp 档位，取值同源
      .height(HosSizes.topBarHeight)
  }
}

@Builder
function emptyTabs() {
}
