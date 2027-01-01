package android.net;

/** 最小替身（stub）：活动网络 / 能力可写，harness 直接改静态字段驱动 isAvailable。 */
public class ConnectivityManager {
    public static final int TYPE_MOBILE = 0;
    public static final int TYPE_WIFI = 1;
    public static final int TYPE_ETHERNET = 9;
    public static final int TYPE_VPN = 17;

    public static Network activeNetworkObj = null;
    public static NetworkCapabilities capsObj = null;
    public static NetworkInfo activeNetworkInfoObj = null;

    public Network getActiveNetwork() {
        return activeNetworkObj;
    }

    public NetworkCapabilities getNetworkCapabilities(Network network) {
        return capsObj;
    }

    public NetworkInfo getActiveNetworkInfo() {
        return activeNetworkInfoObj;
    }
}
