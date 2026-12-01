
package io.github.hik4.todorbit

import android.app.Activity
import android.content.ClipData
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import java.io.File
import java.io.FileNotFoundException

private const val AUTHORITY = "io.tdat.fixtures.todorbit"
private const val APP = "io.github.hik4.todorbit"
private const val VENDOR = "application/vnd.todorbit.import+json"
private const val GENERIC = "application/octet-stream"
private const val FIXTURE = """
{"format":"todorbit-import","version":1,"title":"TDAT Native Course",
"tasks":[{"id":"read","title":"TDAT Native Reading"}]}
"""

/** Only the emulator test APK exposes this fixed synthetic delivery. */
class SmartImportFixtureActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val mode = intent.getStringExtra("mode")
        if (mode == "view" || mode == "share" || mode == "replacement") {
            val uri = Uri.parse("content://$AUTHORITY/$mode")
            val share = mode == "share"
            val delivery = if (share) {
                Intent(Intent.ACTION_SEND).setType(GENERIC)
                    .putExtra(Intent.EXTRA_STREAM, uri)
            } else {
                Intent(Intent.ACTION_VIEW).setDataAndType(uri, VENDOR)
            }
            delivery.setPackage(APP)
            delivery.clipData = ClipData.newRawUri("TDAT synthetic import", uri)
            delivery.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            startActivity(delivery)
        }
        finish()
    }
}

class SmartImportFixtureProvider : ContentProvider() {
    private lateinit var fixtureFile: File
    private lateinit var replacementFile: File

    override fun onCreate(): Boolean {
        fixtureFile = File(requireNotNull(context).cacheDir, "smart-import-fixture.todorbit")
        fixtureFile.writeText(FIXTURE)
        replacementFile = File(requireNotNull(context).cacheDir, "smart-import-replacement.todorbit")
        replacementFile.writeText(FIXTURE.replace("TDAT Native Course", "TDAT Alternate Course"))
        return true
    }

    override fun getType(uri: Uri): String? = when (uri.path) {
        "/view", "/replacement" -> VENDOR
        "/share" -> GENERIC
        else -> null
    }

    private fun fileFor(uri: Uri): File =
        if (uri.path == "/replacement") replacementFile else fixtureFile

    override fun query(
        uri: Uri, projection: Array<out String>?, selection: String?,
        selectionArgs: Array<out String>?, sortOrder: String?,
    ): Cursor? {
        if (getType(uri) == null) return null
        val columns = projection ?: arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
        return MatrixCursor(columns).apply {
            val values: List<Any?> = columns.map { column ->
                when (column) {
                    OpenableColumns.DISPLAY_NAME -> "Synthétique 日本.todorbit"
                    OpenableColumns.SIZE -> fileFor(uri).length()
                    else -> null
                }
            }
            addRow(values.toTypedArray())
        }
    }

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (mode != "r" || getType(uri) == null) throw FileNotFoundException()
        return ParcelFileDescriptor.open(fileFor(uri), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? = throw UnsupportedOperationException()
    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<out String>?): Int =
        throw UnsupportedOperationException()
    override fun delete(uri: Uri, selection: String?, args: Array<out String>?): Int =
        throw UnsupportedOperationException()
}
