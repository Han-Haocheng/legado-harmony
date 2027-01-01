// 重放边界替身：@kit.NetworkKit connection（本 case 只走 NetworkUtils.getAbsoluteURL 纯函数）
export const connection = {
  NetBearType: { BEARER_CELLULAR: 0, BEARER_WIFI: 1, BEARER_BLUETOOTH: 2, BEARER_ETHERNET: 3, BEARER_VPN: 4 },
  getDefaultNetSync() { return { netId: 0 }; },
  getNetCapabilitiesSync() { return { bearerTypes: [] }; },
  getConnectionPropertiesSync() { return { linkAddresses: [] }; },
};
