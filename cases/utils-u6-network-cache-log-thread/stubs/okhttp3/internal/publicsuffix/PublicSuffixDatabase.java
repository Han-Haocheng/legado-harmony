package okhttp3.internal.publicsuffix;

/**
 * 最小替身（stub）：okhttp PublicSuffixDatabase.getEffectiveTldPlusOne 的最小编码。
 * 只覆盖 harness 用例域名用到的公共后缀（com / cn / com.cn / org.cn / co.uk / org）；无规则命中返回 null。
 * 真实 8318 规则 PSL 实现见产品 utils/NetworkUtils.ets（BookSourceUtils 迁移而来的逐条复刻）。
 */
public class PublicSuffixDatabase {
    private static final PublicSuffixDatabase INSTANCE = new PublicSuffixDatabase();
    private static final String[] RULES = {
        "com", "cn", "com.cn", "org.cn", "net.cn", "gov.cn", "org", "net", "co.uk", "org.uk", "co.jp"
    };

    public static PublicSuffixDatabase get() {
        return INSTANCE;
    }

    public String getEffectiveTldPlusOne(String domain) {
        String[] labels = domain.toLowerCase().split("\\.", -1);
        for (int i = 0; i < labels.length; i++) {
            if (labels[i].length() == 0) {
                return null;
            }
        }
        String[] best = null;
        for (String rule : RULES) {
            String[] parts = rule.split("\\.");
            if (parts.length >= labels.length) {
                continue;
            }
            boolean match = true;
            for (int j = 0; j < parts.length; j++) {
                if (!parts[parts.length - 1 - j].equals(labels[labels.length - 1 - j])) {
                    match = false;
                    break;
                }
            }
            if (match && (best == null || parts.length > best.length)) {
                best = parts;
            }
        }
        if (best == null) {
            return null;
        }
        int keep = best.length + 1;
        StringBuilder sb = new StringBuilder();
        for (int i = labels.length - keep; i < labels.length; i++) {
            if (sb.length() > 0) {
                sb.append('.');
            }
            sb.append(labels[i]);
        }
        return sb.toString();
    }
}
