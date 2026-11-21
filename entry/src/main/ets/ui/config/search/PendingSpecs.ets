import { SettingPageBucket, SettingPageInfo, SettingSpec } from './SettingSpec';
import { ConfigRoutes } from '../ConfigNav';

/**
 * 尚未移植的设置页（页级信息 + 项清单），供设置搜索页索引与跳转。
 *
 * 数据来源：上游 feature/settings/search/SettingsSearchCatalog.kt 的 SettingsSearchItem 表
 * （id / 标题 / 描述 / 分组标题）+ values-zh-rCN 文案，按 page 分组由脚本生成；未取到中文文案的条目不入索引。
 * 某页移植时：把该页的结构搬进对应屏文件，并从本文件的 PENDING_BUCKETS 里删掉它。
 * 跳转：这些页的 route 统一是 ConfigRoutes.PENDING，点进去由 ConfigHost 渲染「尚未移植 + 上游路径」。
 */
export const PENDING_BUCKETS: SettingPageBucket[] = [
  new SettingPageBucket(
    new SettingPageInfo(ConfigRoutes.PENDING, '朗读设置', 'ui/book/readaloud 设置页', false),
    [
        new SettingSpec('aloud.cast_voice_pool', '角色声音池', '', '管理角色声音池以及池内启用的音色'),
        new SettingSpec('aloud.cast_bgm_pool', '背景音乐池', '', '导入配乐文件，朗读时作为背景音乐播放'),
        new SettingSpec('aloud.voice_effect', '变声器', '', '管理音高、语速、混响与金属感预设'),
        new SettingSpec('aloud.capsule_style_title', '朗读胶囊设置', '', '正文里各类胶囊的圆角、背景与头像形状位置'),
        new SettingSpec('aloud.read_aloud_engines_and_voices', '朗读引擎与音色', '', '配置朗读引擎、导入音色，音色行可长按试听'),
        new SettingSpec('aloud.multi_role_recognition', '多角色识别', '', '自定义角色标记的包裹符号与声音池分隔符号'),
        new SettingSpec('aloud.regex_cast_rule', '正则角色管理', '', '正文命中指定文字时，换成别的音色念，或者不念改成放音效'),
    ]),
  new SettingPageBucket(
    new SettingPageInfo(ConfigRoutes.PENDING, 'AI 设置', 'ui/config/ai/AiConfigScreen.kt', false),
    [
        new SettingSpec('ai.ai_new_provider', '新建供应商', '供应商', ''),
        new SettingSpec('ai.ai_current_model', '当前模型', '模型', ''),
        new SettingSpec('ai.translation_config', '翻译设置', '任务', ''),
        new SettingSpec('ai.ai_chapter_summary', '章节梗概', '任务', ''),
        new SettingSpec('ai.ai_prompt_config', '提示词设置', '任务', '编辑各 AI 工具的提示词'),
    ]),
  new SettingPageBucket(
    new SettingPageInfo(ConfigRoutes.PENDING, '隐私', 'ui/config/privateConfig/PrivateConfigScreen.kt', false),
    [
        new SettingSpec('private.private_feature_enabled', '启用私密功能', '解锁凭据', '关闭后不再验证、不再脱敏；本地密码与书籍/分组标记都保留。'),
        new SettingSpec('private.set_local_password', '设置本地密码', '解锁凭据', ''),
        new SettingSpec('private.private_content_biometric', '生物识别快捷解锁', '解锁凭据', ''),
        new SettingSpec('private.private_verify_on_enter_group', '进入私密分组时验证', '验证时机', '切换到私密分组后要求验证。'),
        new SettingSpec('private.private_verify_on_open_book', '打开私密书籍时验证', '验证时机', '打开被标记为私密的书籍前要求验证。'),
        new SettingSpec('private.private_verify_on_app_start', '启动应用时验证', '验证时机', '应用启动后立即要求验证，而不是等首次访问私密内容时再验证。'),
        new SettingSpec('private.private_unlock_scope_title', '验证频率', '验证时机', '验证通过后保持有效的时间。'),
        new SettingSpec('private.private_background_grace_title', '离开后重新验证', '验证时机', '离开多久之后需要重新验证。'),
        new SettingSpec('private.notification_permission', '通知权限', '权限与数据', '阅读需要发送通知来显示朗读控制和下载进度。'),
        new SettingSpec('private.background_permission', '后台权限', '权限与数据', ''),
        new SettingSpec('private.firebase_enable_title', '匿名统计', '权限与数据', '允许应用使用Google Firebase进行崩溃和性能统计'),
    ]),
  new SettingPageBucket(
    new SettingPageInfo(ConfigRoutes.PENDING, '章节梗概配置', 'ui/config/ai/summary/AiSummaryConfigScreen.kt', false),
    [
        new SettingSpec('summary.ai_custom_prompt', '自定义提示词', '提示词设置', '点击修改或查看当前章节梗概提示词'),
        new SettingSpec('summary.ai_reset_prompt', '重置提示词', '提示词设置', '提示词模板'),
        new SettingSpec('summary.ai_temperature', '温度', '参数设置', ''),
        new SettingSpec('summary.ai_max_output_tokens', '最大输出 Tokens', '参数设置', ''),
    ]),
  new SettingPageBucket(
    new SettingPageInfo(ConfigRoutes.PENDING, '提示词设置', 'ui/config/ai/prompt/AiPromptConfigScreen.kt', false),
    [
        new SettingSpec('prompt.ai_prompt_restore_all', '全部恢复默认', '', '将所有提示词重置为默认值'),
    ]),
  new SettingPageBucket(
    new SettingPageInfo(ConfigRoutes.PENDING, '自定义颜色', 'ui/config/customTheme/CustomThemeScreen.kt', false),
    [
        new SettingSpec('custom.theme_manage_use_palette_colors', '使用色板生成颜色', '', ''),
        new SettingSpec('custom.seed_color.day', '种子色', '自定义颜色', '白天'),
        new SettingSpec('custom.seed_color.night', '种子色', '自定义颜色', '夜间'),
        new SettingSpec('custom.palette_style', '调色板样式', '自定义颜色', ''),
        new SettingSpec('custom.preferred_contrast', '偏好对比度', '自定义颜色', ''),
        new SettingSpec('custom.material_version', '颜色规格', '自定义颜色', ''),
    ]),
  new SettingPageBucket(
    new SettingPageInfo(ConfigRoutes.PENDING, '主题管理', 'ui/config/themeManage/ThemeManageScreen.kt', false),
    [

    ])
];
