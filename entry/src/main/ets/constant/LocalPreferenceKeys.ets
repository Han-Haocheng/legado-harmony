/**
 * 上游 data/local/preferences/LocalPreferences.kt 的 object LocalPreferencesKeys（48 个键）。
 *
 * 这些键存的是"本地 UI 状态 / 私密内容凭据"一类的一次性状态，上游从独立 DataStore 迁进 settings 后
 * 仍留在同一个键空间里；这里照抄键名，不合并进 PreferKey（上游就是两个对象）。
 * 生成器：help/config/verify/gen-settings.mjs。
 */
export class LocalPreferenceKeys {
  static readonly MIGRATED_TO_SETTINGS: string = '__local_ui_status_migrated_to_settings';
  static readonly SHOW_THEME_REFACTOR_TIP: string = 'show_theme_refactor_tip';
  static readonly SEARCH_LAYOUT_MODE: string = 'search_layout_mode';
  static readonly SEARCH_SCOPE: string = 'search_scope';
  static readonly MATCH_MODE: string = 'match_mode';
  static readonly EXPLORE_LAYOUT_MODE: string = 'explore_layout_mode';
  static readonly EXPLORE_LAYOUT_GRID_PORTRAIT: string = 'explore_layout_grid_portrait';
  static readonly EXPLORE_LAYOUT_GRID_LANDSCAPE: string = 'explore_layout_grid_landscape';
  static readonly READ_URL_IN_BROWSER: string = 'read_url_in_browser';
  static readonly LAST_BACKUP: string = 'last_backup';
  static readonly PASSWORD: string = 'password';
  static readonly PRIVATE_PASSWORD_SALT: string = 'private_password_salt';
  static readonly PRIVATE_PASSWORD_VERIFIER: string = 'private_password_verifier';
  static readonly PRIVATE_BIOMETRIC_ENABLED: string = 'private_biometric_enabled';
  static readonly PRIVATE_BIOMETRIC_ENVELOPE: string = 'private_biometric_envelope';
  static readonly PRIVATE_BIOMETRIC_IV: string = 'private_biometric_iv';
  static readonly PRIVATE_VERIFY_ON_ENTER_GROUP: string = 'private_verify_on_enter_group';
  static readonly PRIVATE_VERIFY_ON_OPEN_BOOK: string = 'private_verify_on_open_book';
  static readonly PRIVATE_VERIFY_ON_APP_START: string = 'private_verify_on_app_start';
  static readonly PRIVATE_UNLOCK_SCOPE: string = 'private_unlock_scope';
  static readonly PRIVATE_ENABLED: string = 'private_enabled';
  static readonly PRIVATE_BACKGROUND_GRACE_SECONDS: string = 'private_background_grace_seconds';
  static readonly PRIVACY_POLICY_OK: string = 'privacy_policy_ok';
  static readonly PERMISSION_CHECKED: string = 'permission_checked';
  static readonly DAILY_READING_GOAL_MINUTES: string = 'daily_reading_goal_minutes';
  static readonly READ_ALOUD_CAPSULE_OFFSET_X: string = 'read_aloud_capsule_offset_x';
  static readonly READ_ALOUD_CAPSULE_OFFSET_Y: string = 'read_aloud_capsule_offset_y';
  static readonly ENABLE_READ_RECORD: string = 'enableReadRecord';
  static readonly HOME_SOURCE_SET_URL: string = 'home_source_set_url';
  static readonly HOME_DASHBOARD_SECTIONS: string = 'home_dashboard_sections';
  static readonly READ_RECORD_DISPLAY_MODE: string = 'readRecordDisplayMode';
  static readonly READ_RECORD_SKIP_DELETE_CONFIRM: string = 'readRecordSkipDeleteConfirm';
  static readonly READ_RECORD_ALIAS_DECISIONS: string = 'readRecordAliasDecisions';
  static readonly COVER_ALBUM_MIGRATED: string = 'cover_album_migrated';
  static readonly SELECTED_COVER_ALBUM_ID: string = 'selected_cover_album_id';
  static readonly SELECTED_LIGHT_COVER_ALBUM_ID: string = 'selected_light_cover_album_id';
  static readonly SELECTED_DARK_COVER_ALBUM_ID: string = 'selected_dark_cover_album_id';
  static readonly CHANGE_SOURCE_CHECK_AUTHOR: string = 'changeSourceCheckAuthor';
  static readonly CHANGE_SOURCE_LOAD_INFO: string = 'changeSourceLoadInfo';
  static readonly CHANGE_SOURCE_LOAD_TOC: string = 'changeSourceLoadToc';
  static readonly CHANGE_SOURCE_LOAD_WORD_COUNT: string = 'changeSourceLoadWordCount';
  static readonly CHANGE_SOURCE_SEARCH_SCOPE: string = 'changeSourceSearchScope';
  static readonly CHECK_SOURCE_TIMEOUT: string = 'checkSourceTimeout';
  static readonly CHECK_SOURCE_SEARCH: string = 'checkSearch';
  static readonly CHECK_SOURCE_DISCOVERY: string = 'checkDiscovery';
  static readonly CHECK_SOURCE_INFO: string = 'checkInfo';
  static readonly CHECK_SOURCE_CATEGORY: string = 'checkCategory';
  static readonly CHECK_SOURCE_CONTENT: string = 'checkContent';
}
