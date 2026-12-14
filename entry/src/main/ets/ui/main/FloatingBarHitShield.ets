import { HosSizes } from '../theme/HosTokens';

/**
 * FloatingBarHitShield（#183 round-5，2026-12-13）：悬浮底栏带内透明拦截遮罩（单一共享组件）。
 *
 * 根因链：#223 dumpLayout 实测 TabBar 层 hitTestBehavior=Transparent（自身与子节点响应、
 * 不阻塞兄弟，SDK 26.0.1 component/enums.d.ts HitTestMode.Transparent 注释原文）；
 * #228 删 FloatingBarInset 垫层后内容直达胶囊带下；#234 的 HitTestMode.Default 只覆盖
 * 胶囊自身几何，胶囊两侧与带内仍放行到下层 TabContent（用户复测 round-5）。用户明确指令
 * 「还是在其下方叠一层透明的拦截遮罩吧」——本组件即该授权的落地，覆盖此前「禁垫层」
 * 纪律（#234 Default 保留，两者叠加：胶囊自身 Default + 带内遮罩 Block）。
 *
 * 设计约束（Lead 任务书 round-5 ①–④）：
 * ① 只吃带内点按不挡 bar 自身——bar 在 HdsTabs 内部悬浮栈上层，遮罩放在 TabContent
 *    内容流末尾（同栈低层），命中顺序天然 bar 优先；
 * ② 高度取官方悬浮底页签默认高 56vp（ux-design/bottomtab「如何使用_1」：悬浮式底部页签
 *    默认高度 56vp；API 默认值档位出处 = viking://resources/huawei/references/ui-design-hdstabs.md/
 *    HdsTabs_底部页签/属性/barHeight.md「悬浮样式 56vp」；令牌 = HosSizes.bottomTabBar，
 *    ui-token-contract §2，#306 P3），不自算；
 * ③ 单一共享组件：4 个 TabContent 复用同一实现（reuse-index 登记族 floatingBarHitShield，
 *    canonical=本文件），禁四份拷贝；
 * ④ 内容视觉零变化：透明背板（Color.Transparent）、不吃滚动、不加 inset、不改滚动接线
 *    （ShellScroller 四屏消费不变）；hitTestBehavior(HitTestMode.Block)（enums.d.ts：自身
 *    响应并阻塞兄弟与祖先——只吞点按，不产生滚动拦截语义）。
 *
 * 使用方式（#293 注释修正 2026-12-14）：MainShell.tabContents 内容流末尾挂一次
 * FloatingBarHitShield()；悬浮胶囊与普通底栏回退（API<23）两分支共用该 Builder，
 * 均挂载本遮罩。拦截面=悬浮胶囊带内两侧与下方；回退分支平铺 bar 不与内容重叠，
 * 遮罩在该分支无可拦穿透面，代码统一挂载不分支。
 */
@Component
export struct FloatingBarHitShield {
  build() {
    Row()
      .width('100%')
      // 官方悬浮式底部页签默认高度 56vp（出处见文件头②）；令牌 HosSizes.bottomTabBar（#306 P3）
      .height(HosSizes.bottomTabBar)
      .backgroundColor(Color.Transparent)
      .hitTestBehavior(HitTestMode.Block)
  }
}
