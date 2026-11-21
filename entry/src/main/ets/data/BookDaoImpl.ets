import { relationalStore } from '@kit.ArkData';
import { Book, ReadConfig } from './entities/Book';
import { BookShelfItem } from './entities/BookShelfItem';
import { BookInfoRule, BookSource, ContentRule, ExploreRule, ReviewRule, SearchRule, TocRule } from './entities/BookSource';
import { BookDao } from './dao/BookDao';

/**
 * BookDao 的 RDB 实现（上游 data/dao/BookDao.kt）。
 *
 * SQL 常量都由上游 @Query 经「Kotlin 常量内联 → 1.0 历史表列名改写 → 命名参数换 ? 」生成，
 * 不要在方法体里另写 SQL：改了上游查询就重跑 .agents 里的生成器。
 * 历史表的结果集列名是 snake_case，read() 按 LegacyColumnMap 的上游列 → 本端列取列；
 * book_sources_part 视图是 camelCase，两者都可能是 BookSourcePart 的来源，所以按双名列解析。
 */

const SQL_SET_READ_RECORD_DISABLED: string = "UPDATE books SET disable_read_record = ? WHERE book_url = ?";

const SQL_FLOW_ROOT: string = "select * from books where type & 8 > 0 and type & 256 = 0 and ((SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 0) & `group_id`) = 0 and (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) and (select show from book_groups where group_id = -4) != 1";

const SQL_FLOW_BOOK_SHELF_ROOT: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books where type & 8 > 0 and type & 256 = 0 and ((SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 0) & `group_id`) = 0 and (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) and (select show from book_groups where group_id = -4) != 1";

const SQL_FLOW_ALL: string = "SELECT * FROM books order by dur_chapter_time desc";

const SQL_GET_ALL: string = "SELECT * FROM books";

const SQL_FLOW_BOOK_SHELF: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC";

const SQL_FLOW_AUDIO: string = "SELECT * FROM books WHERE type & 32 > 0";

const SQL_FLOW_BOOK_SHELF_AUDIO: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 32 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_LOCAL: string = "SELECT * FROM books WHERE type & 256 > 0";

const SQL_GET_LOCAL: string = "SELECT * FROM books WHERE type & 256 > 0";

const SQL_FLOW_BOOK_SHELF_LOCAL: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 256 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_NET_NO_GROUP: string = "select * from books where type & 32 = 0 and type & 4 = 0 and type & 256 = 0 and ((SELECT sum(group_id) FROM book_groups where group_id > 0) & `group_id`) = 0";

const SQL_FLOW_BOOK_SHELF_NET_NO_GROUP: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books where type & 32 = 0 and type & 4 = 0 and type & 256 = 0 and ((SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 0) & `group_id`) = 0 and (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_LOCAL_NO_GROUP: string = "select * from books where type & 256 > 0 and ((SELECT sum(group_id) FROM book_groups where group_id > 0) & `group_id`) = 0";

const SQL_FLOW_BOOK_SHELF_LOCAL_NO_GROUP: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books where type & 256 > 0 and ((SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 0) & `group_id`) = 0 and (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_BY_USER_GROUP: string = "SELECT * FROM books WHERE (`group_id` & ?) > 0";

const SQL_FLOW_BOOK_SHELF_BY_USER_GROUP: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE (`group_id` & ?) > 0 AND ((SELECT is_private FROM book_groups WHERE group_id = ?) = 1 OR (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0))";

const SQL_FLOW_SEARCH: string = "SELECT * FROM books WHERE name like '%'||?||'%' or author like '%'||?||'%' or origin_name like '%'||?||'%'";

const SQL_FLOW_BOOK_SHELF_SEARCH: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE (name like '%'||?||'%' or author like '%'||?||'%' or origin_name like '%'||?||'%' or kind like '%'||?||'%' or custom_tag like '%'||?||'%') AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_UPDATE_ERROR: string = "SELECT * FROM books where type & 16 > 0 order by dur_chapter_time desc";

const SQL_FLOW_BOOK_SHELF_UPDATE_ERROR: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books where type & 16 > 0 and (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) order by dur_chapter_time desc";

const SQL_FLOW_UNREAD: string = "SELECT * FROM books WHERE dur_chapter_index = 0 AND dur_chapter_pos = 0";

const SQL_FLOW_BOOK_SHELF_UNREAD: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE dur_chapter_index = 0 AND dur_chapter_pos = 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_READ_FINISHED: string = "SELECT * FROM books WHERE total_chapter_num > 0 AND dur_chapter_index >= total_chapter_num - 1";

const SQL_FLOW_BOOK_SHELF_READ_FINISHED: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE total_chapter_num > 0 AND dur_chapter_index >= total_chapter_num - 1 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_READ_FINISHED_UPDATE: string = "SELECT * FROM books WHERE total_chapter_num > 0 AND dur_chapter_index >= total_chapter_num - 1 AND can_update = 1";

const SQL_FLOW_BOOK_SHELF_READ_FINISHED_UPDATE: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE total_chapter_num > 0 AND dur_chapter_index >= total_chapter_num - 1 AND can_update = 1 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_READ_FINISHED_COMPLETE: string = "SELECT * FROM books WHERE total_chapter_num > 0 AND dur_chapter_index >= total_chapter_num - 1 AND can_update = 0";

const SQL_FLOW_BOOK_SHELF_READ_FINISHED_COMPLETE: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE total_chapter_num > 0 AND dur_chapter_index >= total_chapter_num - 1 AND can_update = 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_READING: string = "SELECT * FROM books WHERE total_chapter_num > 0 AND dur_chapter_index > 0 AND dur_chapter_index < total_chapter_num - 1";

const SQL_FLOW_BOOK_SHELF_READING: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE total_chapter_num > 0 AND dur_chapter_index > 0 AND dur_chapter_index < total_chapter_num - 1 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_MANGA: string = "SELECT * FROM books WHERE type & 64 > 0";

const SQL_FLOW_VIDEO: string = "SELECT * FROM books WHERE type & 4 > 0";

const SQL_FLOW_BOOK_SHELF_MANGA: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 64 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_BOOK_SHELF_VIDEO: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 4 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_TEXT: string = "SELECT * FROM books WHERE type & 8 > 0";

const SQL_FLOW_BOOK_SHELF_TEXT: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 8 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_GET_BOOKS_BY_GROUP: string = "SELECT * FROM books WHERE (`group_id` & ?) > 0";

const SQL_GET_BOOK_BY_FILE_NAME: string = "select * from books where origin_name = ?";

const SQL_GET_BOOK: string = "SELECT * FROM books WHERE book_url = ?";

const SQL_FLOW_BOOK_COUNT: string = "SELECT COUNT(*) FROM books";

const SQL_FLOW_GET_BOOK: string = "SELECT * FROM books WHERE book_url = ?";

const SQL_GET_BOOK_BY_NAME: string = "SELECT * FROM books WHERE name = ? and author = ?";

const SQL_GET_ALL_USE_BOOK_SOURCE: string = "select distinct bs.* from books, book_sources bs where origin == book_source_url and origin not like 'loc_book%' and origin not like 'webDav::%'";

const SQL_GET_BOOK_BY_ORIGIN: string = "SELECT * FROM books WHERE name = ? and origin = ?";

const SQL_GET_BY_TYPE_ON_LINE: string = "SELECT * FROM books where type & ? > 0 and type & 256 = 0";

const SQL_HAS: string = "select exists(select 1 from books where book_url = ?)";

const SQL_HAS_BY_NAME: string = "select exists(select 1 from books where name = ? and author = ?)";

const SQL_HAS_FILE: string = "select exists(select 1 from books where type & 256 > 0 and (origin_name = ? or (origin != 'loc_book' and origin like '%' || ?)))";

const SQL_DELETE_ALL: string = "DELETE FROM books";

const SQL_UP_PROGRESS: string = "update books set dur_chapter_pos = ? where book_url = ?";

const SQL_UP_READ_PROGRESS: string = "update books set last_check_count = 0, dur_chapter_index = ?, dur_chapter_pos = ?, dur_chapter_time = ? where book_url = ?";

const SQL_UP_READ_ALOUD_PROGRESS: string = "UPDATE books SET last_check_count = 0, dur_chapter_index = ?, dur_chapter_pos = ?, dur_chapter_title = ?, dur_chapter_time = ? WHERE book_url = ?";

const SQL_UP_VIDEO_PLAY_PROGRESS: string = "UPDATE books SET last_check_count = 0, dur_chapter_index = ?, dur_chapter_pos = ?, dur_chapter_title = ?, dur_chapter_time = ? WHERE book_url = ?";

const SQL_UP_SYNC_TIME: string = "UPDATE books SET sync_time = ? WHERE book_url = ? AND sync_time < ?";

const SQL_UP_GROUP: string = "update books set `group_id` = ? where `group_id` = ?";

const SQL_REMOVE_GROUP: string = "update books set `group_id` = `group_id` - ? where `group_id` & ? > 0";

const SQL_DELETE_NOT_SHELF_BOOK: string = "delete from books where type & 1024 > 0";

const SQL_FLOW_ALL_BOOK_SHELF_COUNT: string = "SELECT COUNT(*) FROM books WHERE (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)";

const SQL_FLOW_USER_GROUP_BOOK_COUNT: string = "SELECT COUNT(*) FROM books WHERE (`group_id` & ?) > 0 AND ((SELECT is_private FROM book_groups WHERE group_id = ?) = 1 OR (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0))";

const SQL_FLOW_BOOK_SHELF_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_ROOT_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 8 > 0 AND type & 256 = 0 AND ((SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 0) & `group_id`) = 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) AND (SELECT show FROM book_groups WHERE group_id = -4) != 1 ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_LOCAL_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 256 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_AUDIO_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 32 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_NET_NO_GROUP_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 32 = 0 AND type & 4 = 0 AND type & 256 = 0 AND ((SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 0) & `group_id`) = 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_LOCAL_NO_GROUP_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 256 > 0 AND ((SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 0) & `group_id`) = 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_MANGA_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 64 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_VIDEO_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 4 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_TEXT_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 8 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_UPDATE_ERROR_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE type & 16 > 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_UNREAD_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE dur_chapter_index = 0 AND dur_chapter_pos = 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_READING_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE total_chapter_num > 0 AND dur_chapter_index > 0 AND dur_chapter_index < total_chapter_num - 1 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_READ_FINISHED_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE total_chapter_num > 0 AND dur_chapter_index >= total_chapter_num - 1 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_READ_FINISHED_UPDATE_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE total_chapter_num > 0 AND dur_chapter_index >= total_chapter_num - 1 AND can_update = 1 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_READ_FINISHED_COMPLETE_PREVIEW: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE total_chapter_num > 0 AND dur_chapter_index >= total_chapter_num - 1 AND can_update = 0 AND (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_BOOK_SHELF_PREVIEW_BY_USER_GROUP: string = "SELECT book_url, name, author, origin, origin_name, cover_url, custom_cover_url, dur_chapter_title, dur_chapter_time, dur_chapter_pos, latest_chapter_title, latest_chapter_time, last_check_count, total_chapter_num, dur_chapter_index, type, `group_id`, `order_num`, can_update, ifnull(custom_intro, ifnull(list_intro, intro)) as intro, kind, custom_tag, word_count FROM books WHERE (`group_id` & ?) > 0 AND ((SELECT is_private FROM book_groups WHERE group_id = ?) = 1 OR (`group_id` = 0 OR (`group_id` & (SELECT COALESCE(SUM(group_id), 0) FROM book_groups WHERE group_id > 0 AND is_private = 1)) = 0)) ORDER BY dur_chapter_time DESC LIMIT 10";

const SQL_FLOW_PRIVATE_BOOK_URLS: string = "SELECT book_url FROM books WHERE is_private = 1";

export class BookDaoImpl implements BookDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async setReadRecordDisabled(bookUrl: string, disabled: boolean): Promise<void> {
    await this.store.executeSql(SQL_SET_READ_RECORD_DISABLED, [disabled, bookUrl]);
  }

  async flowRoot(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_ROOT, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfRoot(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_ROOT, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowAll(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_ALL, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getAll(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_ALL, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelf(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowAudio(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_AUDIO, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfAudio(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_AUDIO, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowLocal(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_LOCAL, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getLocal(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_LOCAL, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfLocal(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_LOCAL, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowNetNoGroup(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_NET_NO_GROUP, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfNetNoGroup(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_NET_NO_GROUP, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowLocalNoGroup(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_LOCAL_NO_GROUP, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfLocalNoGroup(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_LOCAL_NO_GROUP, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowByUserGroup(group: number): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BY_USER_GROUP, [group]);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfByUserGroup(group: number): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_BY_USER_GROUP, [group, group]);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowSearch(key: string): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_SEARCH, [key, key, key]);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfSearch(key: string): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_SEARCH, [key, key, key, key, key]);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowUpdateError(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_UPDATE_ERROR, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfUpdateError(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_UPDATE_ERROR, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowUnread(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_UNREAD, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfUnread(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_UNREAD, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowReadFinished(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_READ_FINISHED, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfReadFinished(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_READ_FINISHED, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowReadFinishedUpdate(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_READ_FINISHED_UPDATE, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfReadFinishedUpdate(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_READ_FINISHED_UPDATE, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowReadFinishedComplete(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_READ_FINISHED_COMPLETE, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfReadFinishedComplete(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_READ_FINISHED_COMPLETE, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowReading(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_READING, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfReading(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_READING, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowManga(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_MANGA, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowVideo(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_VIDEO, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfManga(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_MANGA, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfVideo(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_VIDEO, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowText(): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_TEXT, []);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfText(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_TEXT, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getBooksByGroup(group: number): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BOOKS_BY_GROUP, [group]);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getBookByFileName(fileName: string): Promise<Book | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BOOK_BY_FILE_NAME, [fileName]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookDaoImpl.read("Book", rs) as Book;
    } finally {
      rs.close();
    }
  }

  async getBook(bookUrl: string): Promise<Book | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BOOK, [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookDaoImpl.read("Book", rs) as Book;
    } finally {
      rs.close();
    }
  }

  async flowBookCount(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_COUNT, []);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async flowGetBook(bookUrl: string): Promise<Book | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_GET_BOOK, [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookDaoImpl.read("Book", rs) as Book;
    } finally {
      rs.close();
    }
  }

  async getBookByName(name: string, author: string): Promise<Book | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BOOK_BY_NAME, [name, author]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookDaoImpl.read("Book", rs) as Book;
    } finally {
      rs.close();
    }
  }

  async getAllUseBookSource(): Promise<BookSource[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_ALL_USE_BOOK_SOURCE, []);
    try {
      const list: BookSource[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookSource", rs) as BookSource);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getBookByOrigin(name: string, origin: string): Promise<Book | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BOOK_BY_ORIGIN, [name, origin]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookDaoImpl.read("Book", rs) as Book;
    } finally {
      rs.close();
    }
  }

  async getByTypeOnLine(type: number): Promise<Book[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_GET_BY_TYPE_ON_LINE, [type]);
    try {
      const list: Book[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("Book", rs) as Book);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async has(bookUrl: string): Promise<boolean> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_HAS, [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return false;
      }
      return rs.getLong(0) !== 0;
    } finally {
      rs.close();
    }
  }

  async hasByName(name: string, author: string): Promise<boolean> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_HAS_BY_NAME, [name, author]);
    try {
      if (!rs.goToNextRow()) {
        return false;
      }
      return rs.getLong(0) !== 0;
    } finally {
      rs.close();
    }
  }

  async hasFile(fileName: string): Promise<boolean> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_HAS_FILE, [fileName, fileName]);
    try {
      if (!rs.goToNextRow()) {
        return false;
      }
      return rs.getLong(0) !== 0;
    } finally {
      rs.close();
    }
  }

  async insert(book: Book[]): Promise<void> {
    if (book.length === 0) {
      return;
    }
    const rows: string[] = [];
    const args: relationalStore.ValueType[] = [];
    for (let i: number = 0; i < book.length; i++) {
      rows.push("(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)");
      const rowValues: relationalStore.ValueType[] = BookDaoImpl.values(book[i]);
      for (let j: number = 0; j < rowValues.length; j++) {
        args.push(rowValues[j]);
      }
    }
    await this.store.executeSql("INSERT OR REPLACE INTO books(book_url, toc_url, origin, origin_name, name, author, kind, custom_tag, cover_url, custom_cover_url, intro, custom_intro, remark, charset, type, group_id, is_private, latest_chapter_title, latest_chapter_time, last_check_time, last_check_count, total_chapter_num, dur_chapter_title, dur_chapter_index, dur_chapter_pos, dur_chapter_time, word_count, can_update, disable_read_record, order_num, origin_order, variable, read_config, sync_time, list_intro) VALUES " + rows.join(', '), args);
  }

  async update(book: Book[]): Promise<void> {
    for (let i: number = 0; i < book.length; i++) {
      await this.store.executeSql("UPDATE books SET toc_url = ?, origin = ?, origin_name = ?, name = ?, author = ?, kind = ?, custom_tag = ?, cover_url = ?, custom_cover_url = ?, intro = ?, custom_intro = ?, remark = ?, charset = ?, type = ?, group_id = ?, is_private = ?, latest_chapter_title = ?, latest_chapter_time = ?, last_check_time = ?, last_check_count = ?, total_chapter_num = ?, dur_chapter_title = ?, dur_chapter_index = ?, dur_chapter_pos = ?, dur_chapter_time = ?, word_count = ?, can_update = ?, disable_read_record = ?, order_num = ?, origin_order = ?, variable = ?, read_config = ?, sync_time = ?, list_intro = ? WHERE book_url = ?", BookDaoImpl.setValues(book[i]));
    }
  }

  async delete(book: Book[]): Promise<void> {
    for (let i: number = 0; i < book.length; i++) {
      await this.store.executeSql("DELETE FROM books WHERE book_url = ?", BookDaoImpl.pkValues(book[i]));
    }
  }

  async deleteAll(): Promise<void> {
    await this.store.executeSql(SQL_DELETE_ALL, []);
  }

  async upProgress(bookUrl: string, pos: number): Promise<void> {
    await this.store.executeSql(SQL_UP_PROGRESS, [pos, bookUrl]);
  }

  async upReadProgress(bookUrl: string, durChapterIndex: number, durChapterPos: number, durChapterTime: number): Promise<void> {
    await this.store.executeSql(SQL_UP_READ_PROGRESS, [durChapterIndex, durChapterPos, durChapterTime, bookUrl]);
  }

  async upReadAloudProgress(bookUrl: string, chapterIndex: number, chapterPosition: number, chapterTitle: string, updatedAt: number): Promise<void> {
    await this.store.executeSql(SQL_UP_READ_ALOUD_PROGRESS, [chapterIndex, chapterPosition, chapterTitle, updatedAt, bookUrl]);
  }

  async upVideoPlayProgress(bookUrl: string, index: number, pos: number, chapterTitle: string, time: number): Promise<void> {
    await this.store.executeSql(SQL_UP_VIDEO_PLAY_PROGRESS, [index, pos, chapterTitle, time, bookUrl]);
  }

  async upSyncTime(bookUrl: string, syncTime: number): Promise<void> {
    await this.store.executeSql(SQL_UP_SYNC_TIME, [syncTime, bookUrl, syncTime]);
  }

  async upGroup(oldGroupId: number, newGroupId: number): Promise<void> {
    await this.store.executeSql(SQL_UP_GROUP, [newGroupId, oldGroupId]);
  }

  async removeGroup(group: number): Promise<void> {
    await this.store.executeSql(SQL_REMOVE_GROUP, [group, group]);
  }

  async deleteNotShelfBook(): Promise<void> {
    await this.store.executeSql(SQL_DELETE_NOT_SHELF_BOOK, []);
  }

  async flowAllBookShelfCount(): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_ALL_BOOK_SHELF_COUNT, []);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async flowUserGroupBookCount(groupId: number): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_USER_GROUP_BOOK_COUNT, [groupId, groupId]);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async flowBookShelfPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfRootPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_ROOT_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfLocalPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_LOCAL_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfAudioPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_AUDIO_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfNetNoGroupPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_NET_NO_GROUP_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfLocalNoGroupPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_LOCAL_NO_GROUP_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfMangaPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_MANGA_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfVideoPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_VIDEO_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfTextPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_TEXT_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfUpdateErrorPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_UPDATE_ERROR_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfUnreadPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_UNREAD_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfReadingPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_READING_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfReadFinishedPreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_READ_FINISHED_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfReadFinishedUpdatePreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_READ_FINISHED_UPDATE_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfReadFinishedCompletePreview(): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_READ_FINISHED_COMPLETE_PREVIEW, []);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowBookShelfPreviewByUserGroup(groupId: number): Promise<BookShelfItem[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_BOOK_SHELF_PREVIEW_BY_USER_GROUP, [groupId, groupId]);
    try {
      const list: BookShelfItem[] = [];
      while (rs.goToNextRow()) {
        list.push(BookDaoImpl.read("BookShelfItem", rs) as BookShelfItem);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowPrivateBookUrls(): Promise<string[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql(SQL_FLOW_PRIVATE_BOOK_URLS, []);
    try {
      const list: string[] = [];
      while (rs.goToNextRow()) {
        list.push(rs.getString(0));
      }
      return list;
    } finally {
      rs.close();
    }
  }

  /** 行 → 实体 / 投影；只读结果集里真实存在的列（显式列表查询可能缺列，缺列保留默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): Book | BookShelfItem | BookSource {
    if (entity === "Book") {
      const m: Book = new Book();
      const i0: number = BookDaoImpl.idx(rs, "book_url");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.bookUrl = rs.getString(i0);
      }
      const i1: number = BookDaoImpl.idx(rs, "toc_url");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.tocUrl = rs.getString(i1);
      }
      const i2: number = BookDaoImpl.idx(rs, "origin");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.origin = rs.getString(i2);
      }
      const i3: number = BookDaoImpl.idx(rs, "origin_name");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.originName = rs.getString(i3);
      }
      const i4: number = BookDaoImpl.idx(rs, "name");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.name = rs.getString(i4);
      }
      const i5: number = BookDaoImpl.idx(rs, "author");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.author = rs.getString(i5);
      }
      const i6: number = BookDaoImpl.idx(rs, "kind");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.kind = rs.getString(i6);
      }
      const i7: number = BookDaoImpl.idx(rs, "custom_tag");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.customTag = rs.getString(i7);
      }
      const i8: number = BookDaoImpl.idx(rs, "cover_url");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.coverUrl = rs.getString(i8);
      }
      const i9: number = BookDaoImpl.idx(rs, "custom_cover_url");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.customCoverUrl = rs.getString(i9);
      }
      const i10: number = BookDaoImpl.idx(rs, "intro");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.intro = rs.getString(i10);
      }
      const i11: number = BookDaoImpl.idx(rs, "custom_intro");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.customIntro = rs.getString(i11);
      }
      const i12: number = BookDaoImpl.idx(rs, "remark");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.remark = rs.getString(i12);
      }
      const i13: number = BookDaoImpl.idx(rs, "charset");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.charset = rs.getString(i13);
      }
      const i14: number = BookDaoImpl.idx(rs, "type");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.type = rs.getLong(i14);
      }
      const i15: number = BookDaoImpl.idx(rs, "group_id");
      if (i15 >= 0 && !rs.isColumnNull(i15)) {
        m.group = rs.getLong(i15);
      }
      const i16: number = BookDaoImpl.idx(rs, "is_private");
      if (i16 >= 0 && !rs.isColumnNull(i16)) {
        m.isPrivate = rs.getLong(i16) !== 0;
      }
      const i17: number = BookDaoImpl.idx(rs, "latest_chapter_title");
      if (i17 >= 0 && !rs.isColumnNull(i17)) {
        m.latestChapterTitle = rs.getString(i17);
      }
      const i18: number = BookDaoImpl.idx(rs, "latest_chapter_time");
      if (i18 >= 0 && !rs.isColumnNull(i18)) {
        m.latestChapterTime = rs.getLong(i18);
      }
      const i19: number = BookDaoImpl.idx(rs, "last_check_time");
      if (i19 >= 0 && !rs.isColumnNull(i19)) {
        m.lastCheckTime = rs.getLong(i19);
      }
      const i20: number = BookDaoImpl.idx(rs, "last_check_count");
      if (i20 >= 0 && !rs.isColumnNull(i20)) {
        m.lastCheckCount = rs.getLong(i20);
      }
      const i21: number = BookDaoImpl.idx(rs, "total_chapter_num");
      if (i21 >= 0 && !rs.isColumnNull(i21)) {
        m.totalChapterNum = rs.getLong(i21);
      }
      const i22: number = BookDaoImpl.idx(rs, "dur_chapter_title");
      if (i22 >= 0 && !rs.isColumnNull(i22)) {
        m.durChapterTitle = rs.getString(i22);
      }
      const i23: number = BookDaoImpl.idx(rs, "dur_chapter_index");
      if (i23 >= 0 && !rs.isColumnNull(i23)) {
        m.durChapterIndex = rs.getLong(i23);
      }
      const i24: number = BookDaoImpl.idx(rs, "dur_chapter_pos");
      if (i24 >= 0 && !rs.isColumnNull(i24)) {
        m.durChapterPos = rs.getLong(i24);
      }
      const i25: number = BookDaoImpl.idx(rs, "dur_chapter_time");
      if (i25 >= 0 && !rs.isColumnNull(i25)) {
        m.durChapterTime = rs.getLong(i25);
      }
      const i26: number = BookDaoImpl.idx(rs, "word_count");
      if (i26 >= 0 && !rs.isColumnNull(i26)) {
        m.wordCount = rs.getString(i26);
      }
      const i27: number = BookDaoImpl.idx(rs, "can_update");
      if (i27 >= 0 && !rs.isColumnNull(i27)) {
        m.canUpdate = rs.getLong(i27) !== 0;
      }
      const i28: number = BookDaoImpl.idx(rs, "disable_read_record");
      if (i28 >= 0 && !rs.isColumnNull(i28)) {
        m.disableReadRecord = rs.getLong(i28) !== 0;
      }
      const i29: number = BookDaoImpl.idx(rs, "order_num");
      if (i29 >= 0 && !rs.isColumnNull(i29)) {
        m.order = rs.getLong(i29);
      }
      const i30: number = BookDaoImpl.idx(rs, "origin_order");
      if (i30 >= 0 && !rs.isColumnNull(i30)) {
        m.originOrder = rs.getLong(i30);
      }
      const i31: number = BookDaoImpl.idx(rs, "variable");
      if (i31 >= 0 && !rs.isColumnNull(i31)) {
        m.variable = rs.getString(i31);
      }
      const i32: number = BookDaoImpl.idx(rs, "read_config");
      if (i32 >= 0 && !rs.isColumnNull(i32)) {
        m.readConfig = ReadConfig.fromJson(rs.getString(i32));
      }
      const i33: number = BookDaoImpl.idx(rs, "sync_time");
      if (i33 >= 0 && !rs.isColumnNull(i33)) {
        m.syncTime = rs.getLong(i33);
      }
      const i34: number = BookDaoImpl.idx(rs, "list_intro");
      if (i34 >= 0 && !rs.isColumnNull(i34)) {
        m.listIntro = rs.getString(i34);
      }
      return m;
    }
    if (entity === "BookShelfItem") {
      const m: BookShelfItem = new BookShelfItem();
      const i0: number = BookDaoImpl.idx(rs, "book_url");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.bookUrl = rs.getString(i0);
      }
      const i1: number = BookDaoImpl.idx(rs, "name");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.name = rs.getString(i1);
      }
      const i2: number = BookDaoImpl.idx(rs, "author");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.author = rs.getString(i2);
      }
      const i3: number = BookDaoImpl.idx(rs, "origin");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.origin = rs.getString(i3);
      }
      const i4: number = BookDaoImpl.idx(rs, "origin_name");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.originName = rs.getString(i4);
      }
      const i5: number = BookDaoImpl.idx(rs, "cover_url");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.coverUrl = rs.getString(i5);
      }
      const i6: number = BookDaoImpl.idx(rs, "custom_cover_url");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.customCoverUrl = rs.getString(i6);
      }
      const i7: number = BookDaoImpl.idx(rs, "dur_chapter_title");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.durChapterTitle = rs.getString(i7);
      }
      const i8: number = BookDaoImpl.idx(rs, "dur_chapter_time");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.durChapterTime = rs.getLong(i8);
      }
      const i9: number = BookDaoImpl.idx(rs, "dur_chapter_pos");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.durChapterPos = rs.getLong(i9);
      }
      const i10: number = BookDaoImpl.idx(rs, "latest_chapter_title");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.latestChapterTitle = rs.getString(i10);
      }
      const i11: number = BookDaoImpl.idx(rs, "latest_chapter_time");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.latestChapterTime = rs.getLong(i11);
      }
      const i12: number = BookDaoImpl.idx(rs, "last_check_count");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.lastCheckCount = rs.getLong(i12);
      }
      const i13: number = BookDaoImpl.idx(rs, "total_chapter_num");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.totalChapterNum = rs.getLong(i13);
      }
      const i14: number = BookDaoImpl.idx(rs, "dur_chapter_index");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.durChapterIndex = rs.getLong(i14);
      }
      const i15: number = BookDaoImpl.idx(rs, "type");
      if (i15 >= 0 && !rs.isColumnNull(i15)) {
        m.type = rs.getLong(i15);
      }
      const i16: number = BookDaoImpl.idx(rs, "group_id");
      if (i16 >= 0 && !rs.isColumnNull(i16)) {
        m.group = rs.getLong(i16);
      }
      const i17: number = BookDaoImpl.idx(rs, "order_num");
      if (i17 >= 0 && !rs.isColumnNull(i17)) {
        m.order = rs.getLong(i17);
      }
      const i18: number = BookDaoImpl.idx(rs, "can_update");
      if (i18 >= 0 && !rs.isColumnNull(i18)) {
        m.canUpdate = rs.getLong(i18) !== 0;
      }
      const i19: number = BookDaoImpl.idx(rs, "intro");
      if (i19 >= 0 && !rs.isColumnNull(i19)) {
        m.intro = rs.getString(i19);
      }
      const i20: number = BookDaoImpl.idx(rs, "kind");
      if (i20 >= 0 && !rs.isColumnNull(i20)) {
        m.kind = rs.getString(i20);
      }
      const i21: number = BookDaoImpl.idx(rs, "custom_tag");
      if (i21 >= 0 && !rs.isColumnNull(i21)) {
        m.customTag = rs.getString(i21);
      }
      const i22: number = BookDaoImpl.idx(rs, "word_count");
      if (i22 >= 0 && !rs.isColumnNull(i22)) {
        m.wordCount = rs.getString(i22);
      }
      return m;
    }
    if (entity === "BookSource") {
      const m: BookSource = new BookSource();
      const i0: number = BookDaoImpl.idx(rs, "book_source_url");
      if (i0 >= 0 && !rs.isColumnNull(i0)) {
        m.bookSourceUrl = rs.getString(i0);
      }
      const i1: number = BookDaoImpl.idx(rs, "book_source_name");
      if (i1 >= 0 && !rs.isColumnNull(i1)) {
        m.bookSourceName = rs.getString(i1);
      }
      const i2: number = BookDaoImpl.idx(rs, "book_source_group");
      if (i2 >= 0 && !rs.isColumnNull(i2)) {
        m.bookSourceGroup = rs.getString(i2);
      }
      const i3: number = BookDaoImpl.idx(rs, "book_source_type");
      if (i3 >= 0 && !rs.isColumnNull(i3)) {
        m.bookSourceType = rs.getLong(i3);
      }
      const i4: number = BookDaoImpl.idx(rs, "book_url_pattern");
      if (i4 >= 0 && !rs.isColumnNull(i4)) {
        m.bookUrlPattern = rs.getString(i4);
      }
      const i5: number = BookDaoImpl.idx(rs, "custom_order");
      if (i5 >= 0 && !rs.isColumnNull(i5)) {
        m.customOrder = rs.getLong(i5);
      }
      const i6: number = BookDaoImpl.idx(rs, "enabled");
      if (i6 >= 0 && !rs.isColumnNull(i6)) {
        m.enabled = rs.getLong(i6) !== 0;
      }
      const i7: number = BookDaoImpl.idx(rs, "enabled_explore");
      if (i7 >= 0 && !rs.isColumnNull(i7)) {
        m.enabledExplore = rs.getLong(i7) !== 0;
      }
      const i8: number = BookDaoImpl.idx(rs, "js_lib");
      if (i8 >= 0 && !rs.isColumnNull(i8)) {
        m.jsLib = rs.getString(i8);
      }
      const i9: number = BookDaoImpl.idx(rs, "enabled_cookie_jar");
      if (i9 >= 0 && !rs.isColumnNull(i9)) {
        m.enabledCookieJar = rs.getLong(i9) !== 0;
      }
      const i10: number = BookDaoImpl.idx(rs, "concurrent_rate");
      if (i10 >= 0 && !rs.isColumnNull(i10)) {
        m.concurrentRate = rs.getString(i10);
      }
      const i11: number = BookDaoImpl.idx(rs, "header");
      if (i11 >= 0 && !rs.isColumnNull(i11)) {
        m.header = rs.getString(i11);
      }
      const i12: number = BookDaoImpl.idx(rs, "login_url");
      if (i12 >= 0 && !rs.isColumnNull(i12)) {
        m.loginUrl = rs.getString(i12);
      }
      const i13: number = BookDaoImpl.idx(rs, "login_ui");
      if (i13 >= 0 && !rs.isColumnNull(i13)) {
        m.loginUi = rs.getString(i13);
      }
      const i14: number = BookDaoImpl.idx(rs, "login_check_js");
      if (i14 >= 0 && !rs.isColumnNull(i14)) {
        m.loginCheckJs = rs.getString(i14);
      }
      const i15: number = BookDaoImpl.idx(rs, "cover_decode_js");
      if (i15 >= 0 && !rs.isColumnNull(i15)) {
        m.coverDecodeJs = rs.getString(i15);
      }
      const i16: number = BookDaoImpl.idx(rs, "book_source_comment");
      if (i16 >= 0 && !rs.isColumnNull(i16)) {
        m.bookSourceComment = rs.getString(i16);
      }
      const i17: number = BookDaoImpl.idx(rs, "variable_comment");
      if (i17 >= 0 && !rs.isColumnNull(i17)) {
        m.variableComment = rs.getString(i17);
      }
      const i18: number = BookDaoImpl.idx(rs, "last_update_time");
      if (i18 >= 0 && !rs.isColumnNull(i18)) {
        m.lastUpdateTime = rs.getLong(i18);
      }
      const i19: number = BookDaoImpl.idx(rs, "respond_time");
      if (i19 >= 0 && !rs.isColumnNull(i19)) {
        m.respondTime = rs.getLong(i19);
      }
      const i20: number = BookDaoImpl.idx(rs, "weight");
      if (i20 >= 0 && !rs.isColumnNull(i20)) {
        m.weight = rs.getLong(i20);
      }
      const i21: number = BookDaoImpl.idx(rs, "explore_url");
      if (i21 >= 0 && !rs.isColumnNull(i21)) {
        m.exploreUrl = rs.getString(i21);
      }
      const i22: number = BookDaoImpl.idx(rs, "explore_screen");
      if (i22 >= 0 && !rs.isColumnNull(i22)) {
        m.exploreScreen = rs.getString(i22);
      }
      const i23: number = BookDaoImpl.idx(rs, "rule_explore");
      if (i23 >= 0 && !rs.isColumnNull(i23)) {
        m.ruleExplore = ExploreRule.parse(rs.getString(i23));
      }
      const i24: number = BookDaoImpl.idx(rs, "search_url");
      if (i24 >= 0 && !rs.isColumnNull(i24)) {
        m.searchUrl = rs.getString(i24);
      }
      const i25: number = BookDaoImpl.idx(rs, "rule_search");
      if (i25 >= 0 && !rs.isColumnNull(i25)) {
        m.ruleSearch = SearchRule.parse(rs.getString(i25));
      }
      const i26: number = BookDaoImpl.idx(rs, "rule_book_info");
      if (i26 >= 0 && !rs.isColumnNull(i26)) {
        m.ruleBookInfo = BookInfoRule.parse(rs.getString(i26));
      }
      const i27: number = BookDaoImpl.idx(rs, "rule_toc");
      if (i27 >= 0 && !rs.isColumnNull(i27)) {
        m.ruleToc = TocRule.parse(rs.getString(i27));
      }
      const i28: number = BookDaoImpl.idx(rs, "rule_content");
      if (i28 >= 0 && !rs.isColumnNull(i28)) {
        m.ruleContent = ContentRule.parse(rs.getString(i28));
      }
      const i29: number = BookDaoImpl.idx(rs, "rule_review");
      if (i29 >= 0 && !rs.isColumnNull(i29)) {
        m.ruleReview = ReviewRule.parse(rs.getString(i29));
      }
      const i30: number = BookDaoImpl.idx(rs, "event_listener");
      if (i30 >= 0 && !rs.isColumnNull(i30)) {
        m.eventListener = rs.getLong(i30) !== 0;
      }
      const i31: number = BookDaoImpl.idx(rs, "custom_button");
      if (i31 >= 0 && !rs.isColumnNull(i31)) {
        m.customButton = rs.getLong(i31) !== 0;
      }
      const i32: number = BookDaoImpl.idx(rs, "homepage_modules");
      if (i32 >= 0 && !rs.isColumnNull(i32)) {
        m.homepageModules = rs.getString(i32);
      }
      return m;
    }
    throw new Error("未知实体: " + entity);
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** 先按历史表列名（snake_case）找，找不到再按上游列名（视图 / 别名）找 */
  private static idxAny(rs: relationalStore.ResultSet, primary: string, fallback: string): number {
    const primaryIndex: number = BookDaoImpl.idx(rs, primary);
    return primaryIndex >= 0 ? primaryIndex : BookDaoImpl.idx(rs, fallback);
  }

  /** Book → 全列绑定值（boolean 落 1/0） */
  private static values(m: Book): relationalStore.ValueType[] {
    return [m.bookUrl, m.tocUrl, m.origin, m.originName, m.name, m.author, m.kind, m.customTag, m.coverUrl, m.customCoverUrl, m.intro, m.customIntro, m.remark, m.charset, m.type, m.group, m.isPrivate ? 1 : 0, m.latestChapterTitle, m.latestChapterTime, m.lastCheckTime, m.lastCheckCount, m.totalChapterNum, m.durChapterTitle, m.durChapterIndex, m.durChapterPos, m.durChapterTime, m.wordCount, m.canUpdate ? 1 : 0, m.disableReadRecord ? 1 : 0, m.order, m.originOrder, m.variable, m.readConfig === null ? null : ReadConfig.toJson(m.readConfig), m.syncTime, m.listIntro];
  }

  /** Book → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: Book): relationalStore.ValueType[] {
    return [m.tocUrl, m.origin, m.originName, m.name, m.author, m.kind, m.customTag, m.coverUrl, m.customCoverUrl, m.intro, m.customIntro, m.remark, m.charset, m.type, m.group, m.isPrivate ? 1 : 0, m.latestChapterTitle, m.latestChapterTime, m.lastCheckTime, m.lastCheckCount, m.totalChapterNum, m.durChapterTitle, m.durChapterIndex, m.durChapterPos, m.durChapterTime, m.wordCount, m.canUpdate ? 1 : 0, m.disableReadRecord ? 1 : 0, m.order, m.originOrder, m.variable, m.readConfig === null ? null : ReadConfig.toJson(m.readConfig), m.syncTime, m.listIntro, m.bookUrl];
  }

  /** Book → DELETE 的主键绑定值 */
  private static pkValues(m: Book): relationalStore.ValueType[] {
    return [m.bookUrl];
  }
}
