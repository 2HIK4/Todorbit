package io.github.hik4.todorbit;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.Binder;
import android.os.CancellationSignal;
import android.os.FileObserver;
import android.os.ParcelFileDescriptor;
import android.util.Log;
import android.provider.OpenableColumns;

import java.io.File;
import java.io.FileNotFoundException;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Objects;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;

public final class SmartImportFixtureProvider extends ContentProvider {
    static final String AUTHORITY = "io.tdat.fixtures.todorbit";
    static final String VENDOR = "application/vnd.todorbit.import+json";
    static final String GENERIC = "application/octet-stream";
    private static final String FIXTURE = "{\"format\":\"todorbit-import\",\"version\":1,"
            + "\"title\":\"TDAT Native Course\","
            + "\"tasks\":[{\"id\":\"read\",\"title\":\"TDAT Native Reading\"}]}";
    private final AtomicInteger leaseQueries = new AtomicInteger();
    private File fixtureFile;
    private File replacementFile;

    @Override
    public boolean onCreate() {
        File cacheDir = Objects.requireNonNull(getContext()).getCacheDir();
        fixtureFile = new File(cacheDir, "smart-import-fixture.todorbit");
        replacementFile = new File(cacheDir, "smart-import-replacement.todorbit");
        try {
            Files.write(fixtureFile.toPath(), FIXTURE.getBytes(StandardCharsets.UTF_8));
            Files.write(replacementFile.toPath(),
                    FIXTURE.replace("TDAT Native Course", "TDAT Alternate Course")
                            .getBytes(StandardCharsets.UTF_8));
        } catch (IOException error) {
            throw new IllegalStateException("Cannot write the synthetic import fixtures", error);
        }
        return true;
    }

    @Override
    public String getType(Uri uri) {
        String path = uri.getPath();
        if ("/view".equals(path) || "/replacement".equals(path) || "/revoke".equals(path)
                || "/picker".equals(path) || "/lease".equals(path) || "/locked".equals(path)) {
            return VENDOR;
        }
        if ("/share".equals(path)) return GENERIC;
        return null;
    }

    private File fileFor(Uri uri) {
        return "/view".equals(uri.getPath()) || "/share".equals(uri.getPath())
                ? fixtureFile : replacementFile;
    }

    @Override
    public Cursor query(
            Uri uri, String[] projection, String selection, String[] selectionArgs, String sortOrder) {
        if (getType(uri) == null) return null;
        if ("/revoke".equals(uri.getPath())) revokeDuringQuery(uri);
        String[] columns = projection != null
                ? projection : new String[] {OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE};
        MatrixCursor cursor = new MatrixCursor(columns);
        MatrixCursor.RowBuilder row = cursor.newRow();
        for (String column : columns) {
            if (OpenableColumns.DISPLAY_NAME.equals(column)) {
                row.add("Synth\u00e9tique \u65e5\u672c.todorbit");
            } else if (OpenableColumns.SIZE.equals(column)) {
                row.add(fileFor(uri).length());
            } else {
                row.add(null);
            }
        }
        return cursor;
    }

    @Override
    public Cursor query(Uri uri, String[] projection, String selection, String[] selectionArgs,
                        String sortOrder, CancellationSignal cancellationSignal) {
        if ("/locked".equals(uri.getPath())) holdForLock();
        if ("/lease".equals(uri.getPath())) {
            if (leaseQueries.incrementAndGet() == 1) {
                CancellationSignal signal = Objects.requireNonNull(cancellationSignal);
                CountDownLatch canceled = new CountDownLatch(1);
                signal.setOnCancelListener(canceled::countDown);
                Log.i("TDATImportFixture", "leased-query-held");
                try {
                    if (!canceled.await(20, TimeUnit.SECONDS)) {
                        throw new IllegalStateException("Lease query was never canceled");
                    }
                    Log.i("TDATImportFixture", "leased-query-canceled");
                    signal.throwIfCanceled();
                } catch (InterruptedException error) {
                    Thread.currentThread().interrupt();
                    throw new IllegalStateException("Lease fixture was interrupted", error);
                }
            } else {
                Log.i("TDATImportFixture", "leased-query-reopened");
            }
        }
        return query(uri, projection, selection, selectionArgs, sortOrder);
    }

    private void holdForLock() {
        File cache = Objects.requireNonNull(getContext()).getCacheDir();
        CountDownLatch release = new CountDownLatch(1);
        FileObserver observer = new FileObserver(cache, FileObserver.CREATE) {
            @Override
            public void onEvent(int event, String path) {
                if ("tdat-release-lock".equals(path)) release.countDown();
            }
        };
        observer.startWatching();
        try {
            Log.i("TDATImportFixture", "lock-query-held");
            if (!release.await(20, TimeUnit.SECONDS)) {
                throw new IllegalStateException("Lock fixture was never released");
            }
        } catch (InterruptedException error) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException("Lock fixture was interrupted", error);
        } finally {
            observer.stopWatching();
        }
    }

    private void revokeDuringQuery(Uri uri) {
        Context context = Objects.requireNonNull(getContext());
        int pid = Binder.getCallingPid();
        int uid = Binder.getCallingUid();
        int flags = Intent.FLAG_GRANT_READ_URI_PERMISSION;
        long identity = Binder.clearCallingIdentity();
        try {
            int before = context.checkUriPermission(uri, pid, uid, flags);
            // Revoke the activity grant for this isolated synthetic URI.
            context.revokeUriPermission(uri, flags);
            int after = context.checkUriPermission(uri, pid, uid, flags);
            if (before != PackageManager.PERMISSION_GRANTED || after != PackageManager.PERMISSION_DENIED) {
                throw new IllegalStateException("Fixture did not observe a granted then denied URI");
            }
            Log.i("TDATImportFixture", "query-revoked: granted->denied");
        } finally {
            Binder.restoreCallingIdentity(identity);
        }
    }

    @Override
    public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        if (!"r".equals(mode) || getType(uri) == null) throw new FileNotFoundException();
        if ("/revoke".equals(uri.getPath())) {
            Log.e("TDATImportFixture", "revoked-uri-reached-open");
            throw new FileNotFoundException("Revoked fixture unexpectedly reached open");
        }
        if ("/locked".equals(uri.getPath())) Log.i("TDATImportFixture", "lock-data-opened");
        return ParcelFileDescriptor.open(fileFor(uri), ParcelFileDescriptor.MODE_READ_ONLY);
    }

    @Override
    public Uri insert(Uri uri, ContentValues values) {
        throw new UnsupportedOperationException();
    }

    @Override
    public int update(Uri uri, ContentValues values, String selection, String[] selectionArgs) {
        throw new UnsupportedOperationException();
    }

    @Override
    public int delete(Uri uri, String selection, String[] selectionArgs) {
        throw new UnsupportedOperationException();
    }
}
