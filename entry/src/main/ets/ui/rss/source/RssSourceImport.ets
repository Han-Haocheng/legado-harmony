/**
 * RSS 源 JSON 导入 —— 唯一实现已下移 data 层（#550）：
 *   entry/src/main/ets/data/repository/RssSourceJson.ets（解析 + 序列化 canonical，UI 导入共用）。
 * 本文件只保留兼容转发，禁在此再写第二份解析。
 */
export { rssSourceFromJson, parseImportSources, rssSourcesToJson } from '../../../data/repository/RssSourceJson';
