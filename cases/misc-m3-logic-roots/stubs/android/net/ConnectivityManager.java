package android.net;

/** 最小替身：android.net.ConnectivityManager。记录默认网络回调注册/反注册，harness 可直取 lastCallback 驱动。 */
public class ConnectivityManager {
    public static final String CONNECTIVITY_ACTION = "android.net.conn.CONNECTIVITY_CHANGE";

    public int registerCallbackCount = 0;
    public int unregisterCallbackCount = 0;
    public NetworkCallback lastCallback = null;

    public void registerDefaultNetworkCallback(NetworkCallback callback) {
        registerCallbackCount++;
        lastCallback = callback;
    }

    public void unregisterNetworkCallback(NetworkCallback callback) {
        unregisterCallbackCount++;
    }

    public static abstract class NetworkCallback {
        public void onAvailable(Network network) {
        }

        public void onLost(Network network) {
        }
    }
}
