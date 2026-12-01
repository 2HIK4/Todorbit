package io.github.hik4.todorbit;

import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.database.MatrixCursor;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.OpenableColumns;

import java.io.File;
import java.io.FileNotFoundException;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.Objects;

public final class SmartImportFixtureProvider extends ContentProvider {
    static final String AUTHORITY = "io.tdat.fixtures.todorbit";
    static final String VENDOR = "application/vnd.todorbit.import+json";
    static final String GENERIC = "application/octet-stream";
    private static final String FIXTURE = "{\"format\":\"todorbit-import\",\"version\":1,"
            + "\"title\":\"TDAT Native Course\","
            + "\"tasks\":[{\"id\":\"read\",\"title\":\"TDAT Native Reading\"}]}";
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
        if ("/view".equals(path) || "/replacement".equals(path)) return VENDOR;
        if ("/share".equals(path)) return GENERIC;
        return null;
    }

    private File fileFor(Uri uri) {
        return "/replacement".equals(uri.getPath()) ? replacementFile : fixtureFile;
    }

    @Override
    public Cursor query(
            Uri uri, String[] projection, String selection, String[] selectionArgs, String sortOrder) {
        if (getType(uri) == null) return null;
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
    public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        if (!"r".equals(mode) || getType(uri) == null) throw new FileNotFoundException();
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
