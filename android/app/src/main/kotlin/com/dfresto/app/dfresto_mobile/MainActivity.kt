package com.dfresto.app.dfresto_mobile

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.provider.OpenableColumns
import android.speech.tts.TextToSpeech
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.util.Locale

/**
 * Channel "dfresto/file_picker":
 *  - pickFile : buka DocumentsUI (ACTION_OPEN_DOCUMENT) lalu kirim {name, bytes}
 *  - saveFile : buka dialog Simpan Sebagai (ACTION_CREATE_DOCUMENT) lalu tulis bytes
 *
 * Keduanya lewat Storage Access Framework, jadi TIDAK butuh izin storage apa pun.
 */
class MainActivity : FlutterActivity() {
    private val CHANNEL = "dfresto/file_picker"
    private val TTS_CHANNEL = "dfresto/accessibility_tts"
    private val RECEIPT_CHANNEL = "dfresto/receipt"
    private val REQ_PICK = 4711
    private val REQ_SAVE = 4712
    private val REQ_SAVE_PDF = 4713

    private var pendingResult: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tts = TextToSpeech(applicationContext) { status ->
            ttsReady = status == TextToSpeech.SUCCESS
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TTS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "speak" -> {
                        val text = call.argument<String>("text") ?: ""
                        val lang = call.argument<String>("locale") ?: "id"
                        if (text.isBlank()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val engine = tts
                        if (engine == null || !ttsReady) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val targetLocale = if (lang == "en") Locale.US else Locale("id", "ID")
                        val langRes = engine.setLanguage(targetLocale)
                        if (langRes == TextToSpeech.LANG_MISSING_DATA || langRes == TextToSpeech.LANG_NOT_SUPPORTED) {
                            engine.setLanguage(Locale.getDefault())
                        }
                        engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, "dfresto_a11y")
                        result.success(true)
                    }
                    "stop" -> {
                        tts?.stop()
                        result.success(true)
                    }
                    "isAvailable" -> result.success(ttsReady)
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RECEIPT_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "printReceipt" -> {
                        val title = call.argument<String>("title") ?: "Struk D'Fresto POS"
                        val text = call.argument<String>("text") ?: ""
                        if (text.isBlank()) {
                            result.error("EMPTY_TEXT", "Isi struk kosong", null)
                        } else {
                            printReceiptText(title, text, result)
                        }
                    }
                    "saveReceiptPdf" -> {
                        val name = call.argument<String>("name") ?: "struk.pdf"
                        val text = call.argument<String>("text") ?: ""
                        if (text.isBlank()) {
                            result.error("EMPTY_TEXT", "Isi struk kosong", null)
                        } else {
                            try {
                                val bytes = buildReceiptPdfBytes(text)
                                savePdfFile(name, bytes, result)
                            } catch (e: Exception) {
                                result.error("PDF_ERROR", e.message, null)
                            }
                        }
                    }
                    "shareText" -> {
                        val text = call.argument<String>("text") ?: ""
                        val subject = call.argument<String>("subject") ?: "Struk Pembayaran"
                        sharePlainText(text, subject, result)
                    }
                    "shareImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val fileName = call.argument<String>("fileName") ?: "struk.png"
                        val text = call.argument<String>("text") ?: ""
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("NO_BYTES", "Gambar struk kosong", null)
                        } else {
                            sharePngImage(bytes, fileName, text, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setSecure" -> setSecure(call.argument<Boolean>("on") == true, result)
                    "pickFile" -> pickFile(result)
                    "saveFile" -> {
                        val name = call.argument<String>("name") ?: "backup.zip"
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("NO_BYTES", "Data backup kosong", null)
                        } else {
                            saveFile(name, bytes, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        tts?.stop()
        tts?.shutdown()
        tts = null
        super.onDestroy()
    }

    /// Kunci layar dari screenshot & screen recorder (mis. QR pindah owner).
    private fun setSecure(on: Boolean, result: MethodChannel.Result) {
        runOnUiThread {
            if (on) {
                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
            result.success(null)
        }
    }

    private fun pickFile(result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Dialog file masih terbuka", null)
            return
        }
        pendingResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                type = "*/*"
                addCategory(Intent.CATEGORY_OPENABLE)
            }
            startActivityForResult(intent, REQ_PICK)
        } catch (e: Exception) {
            pendingResult = null
            result.error("PICKER_ERROR", e.message, null)
        }
    }

    private fun saveFile(name: String, bytes: ByteArray, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Dialog file masih terbuka", null)
            return
        }
        pendingResult = result
        pendingBytes = bytes
        try {
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                type = "application/zip"
                putExtra(Intent.EXTRA_TITLE, name)
                addCategory(Intent.CATEGORY_OPENABLE)
            }
            startActivityForResult(intent, REQ_SAVE)
        } catch (e: Exception) {
            pendingResult = null
            pendingBytes = null
            result.error("SAVE_ERROR", e.message, null)
        }
    }

    private fun buildReceiptPdfBytes(receiptText: String): ByteArray {
        val doc = PdfDocument()
        try {
            val lines = receiptText.split("\n")
            val pageWidth = 226 // ~80mm thermal roll width in points
            val marginX = 14f
            val topMargin = 20f
            val bottomMargin = 20f
            val lineHeight = 12f
            val contentHeight = (topMargin + bottomMargin + (lines.size.coerceAtLeast(1) * lineHeight)).toInt()
            val pageInfo = PdfDocument.PageInfo.Builder(pageWidth, contentHeight, 1).create()
            val page = doc.startPage(pageInfo)
            val canvas = page.canvas
            canvas.drawColor(Color.WHITE)

            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.BLACK
                textSize = 9.0f
                typeface = Typeface.MONOSPACE
            }

            var y = topMargin + 8f
            for (line in lines) {
                canvas.drawText(line, marginX, y, paint)
                y += lineHeight
            }
            doc.finishPage(page)

            val out = ByteArrayOutputStream()
            doc.writeTo(out)
            return out.toByteArray()
        } finally {
            doc.close()
        }
    }

    private fun savePdfFile(name: String, bytes: ByteArray, result: MethodChannel.Result) {
        if (pendingResult != null) {
            result.error("BUSY", "Dialog file masih terbuka", null)
            return
        }
        pendingResult = result
        pendingBytes = bytes
        try {
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                type = "application/pdf"
                putExtra(Intent.EXTRA_TITLE, name)
                addCategory(Intent.CATEGORY_OPENABLE)
            }
            startActivityForResult(intent, REQ_SAVE_PDF)
        } catch (e: Exception) {
            pendingResult = null
            pendingBytes = null
            result.error("SAVE_ERROR", e.message, null)
        }
    }

    private fun printReceiptText(title: String, receiptText: String, result: MethodChannel.Result) {
        runOnUiThread {
            try {
                val pdfBytes = buildReceiptPdfBytes(receiptText)
                val printManager = getSystemService(Context.PRINT_SERVICE) as PrintManager
                val adapter = object : PrintDocumentAdapter() {
                    override fun onLayout(
                        oldAttributes: PrintAttributes?,
                        newAttributes: PrintAttributes,
                        cancellationSignal: CancellationSignal?,
                        callback: LayoutResultCallback,
                        extras: Bundle?
                    ) {
                        if (cancellationSignal?.isCanceled == true) {
                            callback.onLayoutCancelled()
                            return
                        }
                        val info = PrintDocumentInfo.Builder("$title.pdf")
                            .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                            .setPageCount(1)
                            .build()
                        callback.onLayoutFinished(info, true)
                    }

                    override fun onWrite(
                        pages: Array<out PageRange>?,
                        destination: ParcelFileDescriptor,
                        cancellationSignal: CancellationSignal?,
                        callback: WriteResultCallback
                    ) {
                        try {
                            FileOutputStream(destination.fileDescriptor).use { out ->
                                out.write(pdfBytes)
                            }
                            callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
                        } catch (e: Exception) {
                            callback.onWriteFailed(e.message)
                        }
                    }
                }
                printManager.print(title, adapter, PrintAttributes.Builder().build())
                result.success(true)
            } catch (e: Exception) {
                result.error("PRINT_ERROR", e.message, null)
            }
        }
    }

    private fun sharePlainText(text: String, subject: String, result: MethodChannel.Result) {
        runOnUiThread {
            try {
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                    putExtra(Intent.EXTRA_TEXT, text)
                }
                startActivity(Intent.createChooser(intent, "Bagikan Struk"))
                result.success(true)
            } catch (e: Exception) {
                result.error("SHARE_ERROR", e.message, null)
            }
        }
    }

    private fun sharePngImage(
        bytes: ByteArray,
        fileName: String,
        text: String,
        result: MethodChannel.Result
    ) {
        runOnUiThread {
            try {
                val dir = File(cacheDir, "receipts")
                if (!dir.exists()) dir.mkdirs()
                val safeName = fileName.replace(Regex("[^A-Za-z0-9._-]"), "_")
                val file = File(dir, safeName)
                FileOutputStream(file).use { it.write(bytes) }
                val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    if (text.isNotBlank()) putExtra(Intent.EXTRA_TEXT, text)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                startActivity(Intent.createChooser(intent, "Bagikan Gambar Struk"))
                result.success(true)
            } catch (e: Exception) {
                result.error("SHARE_IMG_ERROR", e.message, null)
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQ_PICK && requestCode != REQ_SAVE && requestCode != REQ_SAVE_PDF) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingResult
        pendingResult = null
        if (result == null) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            pendingBytes = null
            result.success(null) // user batal
            return
        }

        val uri = data.data!!
        try {
            if (requestCode == REQ_PICK) {
                var name = "backup.zip"
                contentResolver.query(uri, null, null, null, null)?.use { c ->
                    val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0 && c.moveToFirst()) name = c.getString(idx)
                }
                val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                if (bytes != null) {
                    result.success(mapOf("name" to name, "bytes" to bytes))
                } else {
                    result.error("READ_ERROR", "Gagal membaca isi file", null)
                }
            } else {
                val bytes = pendingBytes
                pendingBytes = null
                if (bytes == null) {
                    result.error("NO_BYTES", "Data backup kosong", null)
                    return
                }
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                var savedName = uri.lastPathSegment ?: if (requestCode == REQ_SAVE_PDF) "struk.pdf" else "backup.zip"
                contentResolver.query(uri, null, null, null, null)?.use { c ->
                    val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0 && c.moveToFirst()) savedName = c.getString(idx)
                }
                result.success(savedName)
            }
        } catch (e: Exception) {
            pendingBytes = null
            result.error("IO_ERROR", e.message, null)
        }
    }
}
