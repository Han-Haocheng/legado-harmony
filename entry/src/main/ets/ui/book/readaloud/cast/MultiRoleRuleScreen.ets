/**
 * 朗读设置 hub。上游：ui/book/readaloud/cast/MultiRoleRuleScreen.kt（114 行，pin 2e2c63c）
 *   —— 该文件在本 pin 下就是「设置 → 朗读设置」的菜单页，只做跳转，不含增删改；
 *   角色/规则的增删改在 RegexCastRuleScreen.kt 与 VoicePoolScreen.kt（本端已有
 *   cast/RegexCastRuleScreen.ets 247 行、cast/CastVoicePoolScreen.ets）。
 *
 * 组件映射：
 *   AppScaffold + GlassMediumFlexibleTopAppBar → SettingsPage
 *   SearchableSetting + ClickableSettingItem × 7 → ClickableSettingItem
 *   SplicedColumnGroup                          → SettingsGroup
 *
 * 功能点清单（逐条对上游 7 个菜单项）：
 *   [x] 1. 角色声音池 → ROUTE_CAST_VOICES（CastVoicePoolScreen）
 *   [x] 2. 背景音乐池 → ROUTE_CAST_EFFECTS（CastEffectBgmScreen，含 BGM 与变声）
 *   [x] 3. 变声器 → 同上页（本端把 BGM 与变声合并在 CastEffectBgmScreen）
 *   [x] 4. 正则角色规则 → ROUTE_CAST_REGEX（RegexCastRuleScreen，增删改落 RegexCastRuleDaoImpl）
 *   [x] 5. 角色列表 → ROUTE_CAST_ROLES（CastRoleListScreen）
 *   [x] 6. TTS 缓存 → ROUTE_TTS_CACHE（本端新增页）
 *   [ ] 7. 胶囊外观（CapsuleStyle）：不可用 —— CastCapsuleStyle 存储在端上不存在
 *          （全仓 grep 'CastCapsuleStyle' = 0），没有可编辑的样式数据
 *   [ ] 8. 朗读引擎与音色：不可用 —— 引擎注册表未移植，引擎列表无数据源；音色本身在「角色声音池」里
 *   [ ] 9. 多角色识别：不可用 —— 只存在 ReadAloudSettings.multiRoleCast 一个布尔，
 *          上游的四个标记符号设置键未移植
 *
 * 宿主：ConfigRoutes.ALOUD（设置 → 朗读设置）；与上游入口一致。
 */
import { MainNavigator } from '../../../main/MainNavigator';
import { CastPageParam, ROUTE_CAST_REGEX, ROUTE_CAST_VOICES, ROUTE_TTS_CACHE, TtsCacheParam } from '../../../main/MainNavKey';
import {
  ClickableSettingItem,
  SettingsGroup,
  SettingsHintText,
  SettingsPage
} from '../../../config/components/SettingItems';

@Component
export struct MultiRoleRuleScreen {
  onBack: () => void = () => {};

  build() {
    SettingsPage({ title: '朗读设置', onBack: () => { this.onBack(); } }) {
      SettingsGroup({ title: '音色与配音' }) {
        ClickableSettingItem({
          title: '角色声音池',
          description: '按引擎分组的音色；启用 = 进朗读候选，排除 = 用户主动排除',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_VOICES, new CastPageParam());
          }
        })
        ClickableSettingItem({
          title: '正则角色规则',
          description: '正文命中指定文字时换成别的音色念，或不念改放音效',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_REGEX, new CastPageParam());
          }
        })
      }

      SettingsGroup({ title: '缓存' }) {
        ClickableSettingItem({
          title: 'TTS 缓存',
          description: '音频缓存保留时长（缓存文件列表不可用，见该页说明）',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_TTS_CACHE, new TtsCacheParam());
          }
        })
      }

      SettingsGroup({ title: '需从阅读页进入' }) {
        SettingsHintText({
          text: '背景音乐池 / 变声与音效 / 角色列表：上游这三页按「书 + 章」取数据，'
            + '设置上下文里没有书，本端不在这里放入口（放进来会渲染空页）；'
            + '它们在阅读页的「朗读设置」卡片里进入（MainNavGraph 的 ROUTE_CAST_EFFECTS / ROUTE_CAST_ROLES 分支）。'
        })
      }

      SettingsGroup({ title: '不可用项' }) {
        SettingsHintText({
          text: '胶囊外观：不可用 —— 端上没有胶囊样式存储（CastCapsuleStyle 全仓 0 引用），无可编辑数据。'
        })
        SettingsHintText({
          text: '朗读引擎与音色：不可用 —— 引擎注册表未移植；音色本身在「角色声音池」里可管。'
        })
        SettingsHintText({
          text: '多角色识别：不可用 —— 端上只有 multiRoleCast 开关，上游四个角色标记符号的设置键未移植。'
        })
      }
    }
  }
}
