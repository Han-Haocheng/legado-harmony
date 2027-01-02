package android.content;

import android.net.Uri;
import java.io.OutputStream;

/** 最小替身：android.content.ContentResolver（BaseRuleViewModel.exportToUri 的 openOutputStream）。 */
public class ContentResolver {
    public OutputStream openOutputStream(Uri uri) {
        return probe.Probe.openOutputStream(uri.toString());
    }
}
