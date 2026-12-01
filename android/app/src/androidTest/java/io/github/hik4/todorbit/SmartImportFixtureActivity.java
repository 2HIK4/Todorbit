package io.github.hik4.todorbit;

import android.app.Activity;
import android.content.ClipData;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;

/** Runs in the standalone test APK process to exercise cross-package URI grants. */
public final class SmartImportFixtureActivity extends Activity {
    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        String mode = getIntent().getStringExtra("mode");
        if ("view".equals(mode) || "share".equals(mode) || "replacement".equals(mode)
                || "revoke".equals(mode)) {
            Uri uri = Uri.parse("content://" + SmartImportFixtureProvider.AUTHORITY + "/" + mode);
            Intent delivery = "share".equals(mode)
                    ? new Intent(Intent.ACTION_SEND)
                            .setType(SmartImportFixtureProvider.GENERIC)
                            .putExtra(Intent.EXTRA_STREAM, uri)
                    : new Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, SmartImportFixtureProvider.VENDOR);
            delivery.setPackage("io.github.hik4.todorbit");
            delivery.setClipData(ClipData.newRawUri("TDAT synthetic import", uri));
            delivery.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
            startActivity(delivery);
        }
        finish();
    }
}
