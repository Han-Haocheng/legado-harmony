package android.net;

/** 最小替身（stub）：NetworkCapabilities.hasTransport 用布尔数组（索引为 TRANSPORT_* 常量值）。 */
public class NetworkCapabilities {
    public static final int TRANSPORT_CELLULAR = 0;
    public static final int TRANSPORT_WIFI = 1;
    public static final int TRANSPORT_ETHERNET = 3;
    public static final int TRANSPORT_VPN = 4;

    public final boolean[] transports = new boolean[8];

    public boolean hasTransport(int transportType) {
        return transports[transportType];
    }
}
