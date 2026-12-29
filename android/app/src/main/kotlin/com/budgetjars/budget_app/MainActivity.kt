package com.budgetjars.budget_app

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import android.provider.Settings
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.InputStream

class MainActivity : FlutterFragmentActivity() {
    private var pendingSave: Pair<ByteArray, MethodChannel.Result>? = null
    private var pendingOpen: MethodChannel.Result? = null
    private var pendingAllow: MethodChannel.Result? = null
    private val busy get() = pendingSave != null || pendingOpen != null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "budget_app/pdf").setMethodCallHandler { call, result ->
            if (call.method != "render") return@setMethodCallHandler result.notImplemented()
            try {
                result.success(renderPdf(call.arguments()!!))
            } catch (e: Exception) {
                result.error("pdf", e.message, null)
            }
        }
        MethodChannel(messenger, "budget_app/privacy").setMethodCallHandler { call, result ->
            if (call.method != "hideInRecents") return@setMethodCallHandler result.notImplemented()
            hideInRecents(call.arguments()!!)
            result.success(null)
        }
        MethodChannel(messenger, "budget_app/reminders").setMethodCallHandler { call, result ->
            when (call.method) {
                "schedule" -> {
                    Reminders.replace(this, call.arguments()!!)
                    result.success(null)
                }
                "allow" -> allowNotifications(result)
                "status" -> result.success(
                    mapOf("allowed" to Reminders.allowed(this), "exact" to Reminders.exact(this))
                )
                "settings" -> {
                    openReminderSettings(exact = call.arguments()!!)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(messenger, "budget_app/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "save" -> save(call.argument("name")!!, call.argument("type")!!, call.argument("bytes")!!, result)
                "open" -> open(result)
                else -> result.notImplemented()
            }
        }
    }

    /** Asks to show notifications, if Android needs that. Answers whether it may. */
    private fun allowNotifications(result: MethodChannel.Result) {
        val granted = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        if (granted || pendingAllow != null) return result.success(Reminders.allowed(this))
        pendingAllow = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), ALLOW_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != ALLOW_REQUEST) return
        pendingAllow?.success(Reminders.allowed(this))
        pendingAllow = null
    }

    private fun openReminderSettings(exact: Boolean) {
        val app = Uri.fromParts("package", packageName, null)
        val intent = when {
            exact && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ->
                Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, app)
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O ->
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            else -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)
        }
        try {
            startActivity(intent)
        } catch (e: ActivityNotFoundException) {
            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app))
        }
    }

    private fun hideInRecents(hide: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(!hide)
        } else if (hide) {
            // Older versions can only do this by blocking screenshots as well.
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    /** Lets the user pick a folder. Answers false if they cancel. */
    private fun save(name: String, type: String, bytes: ByteArray, result: MethodChannel.Result) {
        if (busy) return result.error("busy", "Another file is open.", null)
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(type)
            .putExtra(Intent.EXTRA_TITLE, name)
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, SAVE_REQUEST)
            pendingSave = bytes to result
        } catch (e: ActivityNotFoundException) {
            result.error("save", "This phone has no app for choosing a folder.", null)
        }
    }

    /** Lets the user pick a file. Answers with its name and bytes, or null if they cancel. */
    private fun open(result: MethodChannel.Result) {
        if (busy) return result.error("busy", "Another file is open.", null)
        // Phones disagree on the type of a CSV file, so any file can be picked.
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, OPEN_REQUEST)
            pendingOpen = result
        } catch (e: ActivityNotFoundException) {
            result.error("open", "This phone has no app for choosing a file.", null)
        }
    }

    private fun finishOpen(uri: Uri?) {
        val result = pendingOpen ?: return
        pendingOpen = null
        if (uri == null) return result.success(null)
        // Files from an online drive are downloaded here, so stay off the main thread.
        Thread {
            try {
                val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: ""
                val bytes = contentResolver.openInputStream(uri)!!.use { readUpTo(it, MAX_FILE_SIZE) }
                runOnUiThread {
                    if (bytes == null) result.error("open", "The file is larger than 30 MB.", null)
                    else result.success(mapOf("name" to name, "bytes" to bytes))
                }
            } catch (e: Exception) {
                runOnUiThread { result.error("open", e.message, null) }
            }
        }.start()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == OPEN_REQUEST) return finishOpen(data?.data.takeIf { resultCode == RESULT_OK })
        if (requestCode != SAVE_REQUEST) return
        val (bytes, result) = pendingSave ?: return
        pendingSave = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) return result.success(false)
        try {
            contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
            result.success(true)
        } catch (e: Exception) {
            result.error("save", e.message, null)
        }
    }
}

private const val SAVE_REQUEST = 4701
private const val OPEN_REQUEST = 4702
private const val ALLOW_REQUEST = 4703
private const val MAX_FILE_SIZE = 30 shl 20

/** All bytes of [input], or null if there are more than [limit]. */
private fun readUpTo(input: InputStream, limit: Int): ByteArray? {
    val out = ByteArrayOutputStream()
    val buffer = ByteArray(64 * 1024)
    while (true) {
        val n = input.read(buffer)
        if (n < 0) return out.toByteArray()
        if (out.size() + n > limit) return null
        out.write(buffer, 0, n)
    }
}

// A4 in points.
private const val PAGE_WIDTH = 595
private const val PAGE_HEIGHT = 842
private const val MARGIN = 48f
private const val AMOUNT_WIDTH = 150

/**
 * Draws lines of (style, text, amount) as an A4 PDF. Android's own text layout
 * is used because it shapes Sinhala and Tamil correctly.
 */
private fun renderPdf(lines: List<List<String>>): ByteArray {
    val document = PdfDocument()
    try {
        var page = document.startPage(PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, 1).create())
        var y = MARGIN
        for ((style, text, amount) in lines) {
            val bold = style != "row" && style != "note"
            val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = when (style) {
                    "title" -> 22f
                    "heading" -> 14f
                    else -> 11f
                }
                typeface = if (bold) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
                color = if (style == "note") 0xFF48636B.toInt() else 0xFF0B3540.toInt()
            }
            val fullWidth = PAGE_WIDTH - 2 * MARGIN.toInt()
            val width = if (amount.isEmpty()) fullWidth else fullWidth - AMOUNT_WIDTH
            val layout = StaticLayout.Builder.obtain(text, 0, text.length, paint, width)
                .setAlignment(Layout.Alignment.ALIGN_NORMAL)
                .build()
            val before = if (style == "heading") 18f else 4f

            // Keep a heading together with the line that follows it.
            val needed = before + layout.height + if (style == "heading") 24f else 0f
            if (y + needed > PAGE_HEIGHT - MARGIN) {
                document.finishPage(page)
                val number = document.pages.size + 1
                page = document.startPage(PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, number).create())
                y = MARGIN
            }

            val canvas: Canvas = page.canvas
            y += before
            if (style == "total") {
                val rule = Paint().apply { color = 0xFF9FB2B6.toInt(); strokeWidth = 0.75f }
                canvas.drawLine(MARGIN, y - 1f, PAGE_WIDTH - MARGIN, y - 1f, rule)
            }
            canvas.save()
            canvas.translate(MARGIN, y)
            layout.draw(canvas)
            canvas.restore()
            if (amount.isNotEmpty()) {
                paint.textAlign = Paint.Align.RIGHT
                canvas.drawText(amount, PAGE_WIDTH - MARGIN, y + layout.getLineBaseline(0), paint)
            }
            y += layout.height
        }
        document.finishPage(page)
        return ByteArrayOutputStream().also { document.writeTo(it) }.toByteArray()
    } finally {
        document.close()
    }
}
