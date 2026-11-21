/**
 * RSS 大变量存储 —— 上游 help/RuleBigDataHelp.kt 的 RSS 分支（putRssVariable / getRssVariable）。
 *
 * 平台边界：上游把每个变量写成一个文件（externalFiles/ruleData/rss/<md5(origin)>/<md5(link)>/<md5(key)>.txt），
 * 进程重启后仍在；鸿蒙端当前没有 externalFiles 注入点，这里用进程内 Map 保存，键仍按上游的
 * md5(origin)/md5(link)/md5(key) 三段拼接，重启即失效。
 * 语义边界只在「是否跨进程存活」，不在「按什么键存取」：同名变量的覆盖、value=null 的删除、
 * get 不到时的 null 都与上游一致。等文件目录注入点落地后把存储换成 fileIo 即可，调用方不用改。
 */
import { md5Encode } from '../../utils/MD5Utils';

const STORE: Map<string, string> = new Map<string, string>();

/** 上游 RuleBigDataHelp.putRssVariable：value=null 删除，否则写入 */
export function putRssVariable(origin: string, link: string, key: string, value: string | null): void {
  const storeKey: string = md5Encode(origin) + '/' + md5Encode(link) + '/' + md5Encode(key);
  if (value === null) {
    STORE.delete(storeKey);
  } else {
    STORE.set(storeKey, value);
  }
}

/** 上游 RuleBigDataHelp.getRssVariable：不存在返回 null */
export function getRssVariable(origin: string, link: string, key: string): string | null {
  const storeKey: string = md5Encode(origin) + '/' + md5Encode(link) + '/' + md5Encode(key);
  const value: string | undefined = STORE.get(storeKey);
  return value === undefined ? null : value;
}

/** 清空（等价上游 clearInvalid 里对 rssData 的清理；供调试/退出登录场景使用） */
export function clearRssVariables(): void {
  STORE.clear();
}
