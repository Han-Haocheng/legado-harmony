// @kit.ArkTS 最小 shim。
export const util = {
  TextDecoder: { create: () => ({ decodeToString: (u8) => new TextDecoder('utf-8').decode(u8) }) },
  TextEncoder: class { encode(s) { return new TextEncoder().encode(s); } },
  generateRandomUUID: () => "00000000-0000-4000-8000-000000000000",
};
