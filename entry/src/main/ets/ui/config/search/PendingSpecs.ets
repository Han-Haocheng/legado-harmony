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
    new SettingPageInfo(ConfigRoutes.PENDING, '漫画设置', 'feature/settings/manga/MangaConfigScreen.kt', false),
    [
        new SettingSpec('manga.show_manga_ui', '漫画浏览', '', ''),
        new SettingSpec('manga.manga_reader_scale_type', '页面缩放模式', '', ''),
        new SettingSpec('manga.manga_reader_wide_page', '宽页处理', '', ''),
        new SettingSpec('manga.manga_reader_zoom_start', '缩放起始位置', '', ''),
        new SettingSpec('manga.manga_reader_double_page', '双页模式', '', ''),
        new SettingSpec('manga.manga_reader_double_page_cover_single', '章节封面保持单页', '', ''),
        new SettingSpec('manga.manga_reader_double_page_invert', '反转双页顺序', '', ''),
        new SettingSpec('manga.manga_reader_double_page_shift', '双页错位一页', '', ''),
        new SettingSpec('manga.manga_reader_hide_edge_prompt', '隐藏章节首尾提示', '', ''),
        new SettingSpec('manga.manga_reader_pinch_zoom', '允许双指缩放', '', ''),
        new SettingSpec('manga.manga_reader_tap_turn', '点击区域翻页', '', ''),
        new SettingSpec('manga.manga_reader_long_press_save', '长按保存图片', '', ''),
        new SettingSpec('manga.manga_reader_volume_page', '音量键翻页', '', ''),
        new SettingSpec('manga.manga_reader_reverse_volume', '反转音量键', '', ''),
        new SettingSpec('manga.manga_reader_auto_speed', '翻页/滚动速度', '', ''),
        new SettingSpec('manga.manga_reader_scroll_animation', '滚动动画', '', ''),
        new SettingSpec('manga.manga_reader_image_fade', '图片淡入', '', ''),
        new SettingSpec('manga.manga_reader_auto_background', '自动页面背景色', '', ''),
        new SettingSpec('manga.background_color', '背景色', '', ''),
        new SettingSpec('manga.manga_reader_grayscale', '灰度模式', '', ''),
        new SettingSpec('manga.manga_reader_eink', '墨水屏模式', '', ''),
        new SettingSpec('manga.manga_reader_eink_threshold', '墨水屏阈值', '', ''),
        new SettingSpec('manga.manga_reader_preload_chapter', '预加载当前章图片', '', ''),
        new SettingSpec('manga.manga_reader_auto_offline_cache', '自动离线缓存', '', ''),
        new SettingSpec('manga.pre_download', '向后预下载', '', ''),
        new SettingSpec('manga.pre_download_prev', '向前预下载', '', ''),
        new SettingSpec('manga.download_cache_config', '下载与缓存', '', ''),
        new SettingSpec('manga.ai_config', 'AI 设置', '', ''),
    ]),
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
    new SettingPageInfo(ConfigRoutes.PENDING, '封面设置', 'ui/config/coverConfig/CoverConfigScreen.kt', false),
    [
        new SettingSpec('cover.only_wifi', '仅 WiFi', '', '仅在 WiFi 下加载网络封面'),
        new SettingSpec('cover.cover_rule', '封面规则', '', '进入详情页时使用封面规则重新获取封面'),
        new SettingSpec('cover.use_default_cover', '总是使用默认封面', '', '总是显示默认封面（不显示网络封面）'),
        new SettingSpec('cover.default_cover', '默认封面', '', ''),
        new SettingSpec('cover.cover_show_shadow', '显示字体阴影', '', ''),
        new SettingSpec('cover.cover_show_stroke', '显示字体描边', '', ''),
        new SettingSpec('cover.default_color', '使用默认字体颜色', '', ''),
        new SettingSpec('cover.cover_restrict_ratio', '限制封面比例', '', '开启时封面固定 5:7 显示；关闭后搜索、发现与书籍详情页封面按原图宽高比自适应'),
        new SettingSpec('cover.cover_info_orientation', '封面信息方向', '', ''),
        new SettingSpec('cover.network_book_badge_setting', '网络书籍角标设置', '网络书籍角标设置', ''),
        new SettingSpec('cover.text_color.day', '正文', '白天', ''),
        new SettingSpec('cover.text_shadow_color.day', '阴影', '白天', ''),
        new SettingSpec('cover.cover_show_name.day', '显示书名', '白天', '封面上显示书名'),
        new SettingSpec('cover.cover_show_author.day', '显示作者', '白天', '封面上显示作者'),
        new SettingSpec('cover.text_color.night', '正文', '夜间', ''),
        new SettingSpec('cover.text_shadow_color.night', '阴影', '夜间', ''),
        new SettingSpec('cover.cover_show_name.night', '显示书名', '夜间', '封面上显示书名'),
        new SettingSpec('cover.cover_show_author.night', '显示作者', '夜间', '封面上显示作者'),
    ]),
  new SettingPageBucket(
    new SettingPageInfo(ConfigRoutes.PENDING, '段评气泡', 'ui/config/bubble/BubbleConfigScreen.kt', false),
    [
        new SettingSpec('bubble.bubble_force_software', '强制使用软件气泡', '', '识别正文图片形式的段评入口，并使用当前气泡样式渲染'),
        new SettingSpec('bubble.bubble_add_manual', '手动创建', '', '以内置气泡为起点改它的 SVG 模板'),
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
