/*
 * CastRoleBinding.ets —— 角色绑定音色的 canonical 写路径（issue #571 批 3b / 批 4c）。
 *
 * 单一真源：`cast.role.bind`（bridge/methods/ReadAloudMethods.ets）与 `readaloud.control` 的
 * `bindCastVoice`（bridge/methods/ControlMethods.ets）共用本函数，禁止在别处再写第二份
 * 「按 bookUrl 找角色 → 改 voiceId → update」写库。
 *
 * 上游依据：ReadAloudViewModel.ets:416-447（bindCastVoice = cast_characters.voiceId 更新，updatedAt=now）；
 * 本端 canonical DAO 写口：AppModule.castCharacters.getByBook / update。
 * 语义：按 bookUrl 取角色行，命中 id 则改 voiceId + updatedAt 并落库，返回 true；
 * 不存在返回 false（调用方决定报错/信封，不静默造行）。
 */
import { AppModule } from '../di/AppModule';
import { CastCharacter } from '../data/entities/CastCharacter';

export async function bindCastRole(bookUrl: string, roleId: string, voiceId: string): Promise<boolean> {
  const rows: CastCharacter[] = await AppModule.castCharacters.getByBook(bookUrl);
  let target: CastCharacter | null = null;
  for (let i = 0; i < rows.length; i++) {
    if (rows[i].id === roleId) {
      target = rows[i];
      break;
    }
  }
  if (target === null) {
    return false;
  }
  target.voiceId = voiceId;
  target.updatedAt = Date.now();
  await AppModule.castCharacters.update(target);
  return true;
}
