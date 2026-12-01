package io.github.hik4.todorbit;

import android.app.Activity;
import android.content.ClipData;
import android.content.IntentFilter;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.os.Build;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;

/** Runs in the standalone test APK process to exercise cross-package URI grants. */
public final class SmartImportFixtureActivity extends Activity {
    private static final String RETURN_PICKER = "io.tdat.fixtures.RETURN_PICKER";
    private BroadcastReceiver pickerReturn;

    private void awaitReturn(boolean deliverDocument) {
        pickerReturn = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                if (deliverDocument) {
                    Uri uri = Uri.parse("content://" + SmartImportFixtureProvider.AUTHORITY + "/picker");
                    Intent result = new Intent().setDataAndType(uri, SmartImportFixtureProvider.VENDOR);
                    result.setClipData(ClipData.newRawUri("TDAT synthetic picker result", uri));
                    result.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    SmartImportFixtureActivity.this.setResult(RESULT_OK, result);
                    android.util.Log.i("TDATImportFixture", "picker-result-returned");
                }
                finish();
            }
        };
        IntentFilter filter = new IntentFilter(RETURN_PICKER);
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(pickerReturn, filter, "android.permission.DUMP", null, Context.RECEIVER_EXPORTED);
        } else {
            registerReceiver(pickerReturn, filter, "android.permission.DUMP", null);
        }
        android.util.Log.i("TDATImportFixture",
                deliverDocument ? "picker-awaiting-result" : "overlay-awaiting-return");
    }

    @Override
    protected void onDestroy() {
        if (pickerReturn != null) unregisterReceiver(pickerReturn);
        super.onDestroy();
    }

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        String mode = getIntent().getStringExtra("mode");
        if ("picker".equals(mode) || "overlay".equals(mode)) {
            awaitReturn("picker".equals(mode));
            return;
        }
        if ("view".equals(mode) || "share".equals(mode) || "replacement".equals(mode)
                || "revoke".equals(mode) || "lease".equals(mode) || "locked".equals(mode)) {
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
