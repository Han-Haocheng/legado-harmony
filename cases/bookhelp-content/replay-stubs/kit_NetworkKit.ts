// [case-glue] 边界替身：@kit.NetworkKit connection（isWifiConnect 由 __netKitState.wifi 控制）。
export const __netKitState: { wifi: boolean; netId: number } = { wifi: false, netId: 1 };

export const connection = {
  NetBearType: { BEARER_WIFI: 1, BEARER_CELLULAR: 0 },
  getDefaultNetSync(): { netId: number } { return { netId: __netKitState.netId }; },
  getNetCapabilitiesSync(_network: any): { bearerTypes: number[] } {
    return { bearerTypes: __netKitState.wifi ? [1] : [0] };
  },
};
