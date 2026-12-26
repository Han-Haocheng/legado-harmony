/**
 * 朗读设置 hub。上游：ui/book/readaloud/cast/MultiRoleRuleScreen.kt（114 行，pin 2e2c63c）
 *   —— 该文件在本 pin 下就是「设置 → 朗读设置」的菜单页，只做跳转，不含增删改；
 *   角色/规则的增删改在 RegexCastRuleScreen.kt 与 VoicePoolScreen.kt（本端已有
 *   cast/RegexCastRuleScreen.ets 247 行、cast/CastVoicePoolScreen.ets）。
 *
 * 组件映射：
 *   AppScaffold + GlassMediumFlexibleTopAppBar → SettingsPage
 *   SearchableSetting + NavRow × 7 → NavRow
 *   SplicedColumnGroup                          → SettingsGroup
 *
 * 功能点清单（逐条对上游 7 个菜单项）：
 *   [x] 1. 角色声音池（cast_voice_pool）→ ROUTE_CAST_VOICES（CastVoicePoolScreen）
 *   [x] 2. 背景音乐池（cast_bgm_pool）→ ROUTE_CAST_EFFECTS（CastEffectBgmScreen，focus=bgm）
 *   [x] 3. 变声器（voice_effect）→ ROUTE_CAST_EFFECTS（同页，focus=effect；两入口不合并）
 *   [x] 4. 正则角色规则（regex_cast_rule）→ ROUTE_CAST_REGEX（RegexCastRuleScreen，落 RegexCastRuleDaoImpl）
 *   [x] 5. TTS 缓存（本端额外入口，上游 7 项里没有）→ ROUTE_TTS_CACHE
 *   [x] 7. 胶囊外观（CapsuleStyle）→ ROUTE_CAST_CAPSULE_STYLE（CastCapsuleStyleScreen；
 *          数据面 = CastCapsuleStyleStore，cast_prefs 的 capsuleStyle_role / _placeholder / _bgm 三键）
 *   [ ] 8. 朗读引擎与音色：不可用 —— 引擎注册表未移植，引擎列表无数据源；音色本身在「角色声音池」里
 *   [x] 10. 导入 MultiTTS 语音包（本端新增，上游无此项，issue #392）：落 HttpTTS 源 + 音色目录
 *   [x] 9. 多角色识别（multi_role_recognition）→ ROUTE_CAST_RECOGNITION（CastSyntaxStore：cast_prefs 4 键）
 *
 * 宿主：ConfigRoutes.ALOUD（设置 → 朗读设置）；与上游入口一致。
 */
import { MainNavigator } from '../../../../ui/main/MainNavigator';
import { CastPageParam, MultiTtsImportParam, ROUTE_CAST_CAPSULE_STYLE, ROUTE_CAST_EFFECTS, ROUTE_CAST_RECOGNITION, ROUTE_CAST_REGEX, ROUTE_CAST_VOICES, ROUTE_MULTITTS_IMPORT, ROUTE_TTS_CACHE, TtsCacheParam } from '../../../main/MainNavKey';
import { SettingsPage, SettingsGroup, SettingsHintText, NavRow } from '../../../common';

@Component
export struct MultiRoleRuleScreen {
  onBack: () => void = () => {};

  build() {
    SettingsPage({ title: '朗读设置', onBack: () => { this.onBack(); } }) {
      SettingsGroup({ title: '朗读设置（上游 7 项）' }) {
        NavRow({
          title: '角色声音池',
          description: 'aloud.cast_voice_pool：按引擎分组的音色；启用 = 进朗读候选，排除 = 用户主动排除',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_VOICES, new CastPageParam());
          }
        })
        NavRow({
          title: '背景音乐池',
          description: 'aloud.cast_bgm_pool：朗读时按段落插入的 BGM（与本页共用 CastEffectBgmScreen，focus=bgm）',
          onClickAction: () => {
            const param: CastPageParam = new CastPageParam();
            param.focus = 'bgm';
            MainNavigator.navigateToRoute(ROUTE_CAST_EFFECTS, param);
          }
        })
        NavRow({
          title: '变声器',
          description: 'aloud.voice_effect：正则命中后换音色或放音效（focus=effect）',
          onClickAction: () => {
            const param: CastPageParam = new CastPageParam();
            param.focus = 'effect';
            MainNavigator.navigateToRoute(ROUTE_CAST_EFFECTS, param);
          }
        })
        NavRow({
          title: '正则角色规则',
          description: 'aloud.regex_cast_rule：正文命中指定文字时换成别的音色念，或不念改放音效',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_REGEX, new CastPageParam());
          }
        })
        NavRow({
          title: '朗读胶囊设置',
          description: 'aloud.capsule_style_title：角色/未分配/配乐三类胶囊的圆角、底色与头像形状位置',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_CAPSULE_STYLE, new CastPageParam());
          }
        })
      }

      SettingsGroup({ title: '角色识别' }) {
        NavRow({
          title: '多角色识别',
          description: 'aloud.multi_role_recognition：设置角色标记符号（开始/结束/池开始/池结束）与预览',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_CAST_RECOGNITION, new CastPageParam());
          }
        })
      }

      SettingsGroup({ title: '数据面未建（上游 1 项）' }) {
        SettingsHintText({
          text: '朗读引擎与音色（aloud.read_aloud_engines_and_voices）：数据面未建 —— 引擎注册表未移植，引擎列表无数据源；MultiTTS 语音包导入（下方「本端额外入口」）是目前唯一能产生 HTTP TTS 源的入口。'
        })
      }

      SettingsGroup({ title: '本端额外入口' }) {
        NavRow({
          title: 'TTS 缓存（上游无此项）',
          description: '本端额外入口：上游缓存在朗读设置/缓存域，不在这 7 项里；此处便于点检缓存保留时长',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_TTS_CACHE, new TtsCacheParam());
          }
        })
        NavRow({
          title: '导入 MultiTTS 语音包',
          description: '本端新增入口（issue #392）：选目录/.zip → 预检未支持引擎 → 确认导入，落库为 HTTP TTS 源 + 音色目录',
          onClickAction: () => {
            MainNavigator.navigateToRoute(ROUTE_MULTITTS_IMPORT, new MultiTtsImportParam());
          }
        })
      }
    }
  }
}