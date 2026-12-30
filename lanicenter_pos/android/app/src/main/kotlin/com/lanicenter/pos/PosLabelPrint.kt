package com.lanicenter.pos

import android.content.Context
import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import java.io.FileOutputStream

object PosLabelPrint {
    fun printOne(context: Context, name: String, barcode: String, price: String): String {
        val manager = context.getSystemService(Context.PRINT_SERVICE) as? PrintManager ?: return "Print failed"
        val adapter = object : PrintDocumentAdapter() {
            override fun onLayout(
                oldAttributes: PrintAttributes?,
                newAttributes: PrintAttributes?,
                cancellationSignal: CancellationSignal,
                callback: LayoutResultCallback,
                extras: Bundle?,
            ) {
                if (cancellationSignal.isCanceled) {
                    callback.onLayoutCancelled()
                    return
                }
                callback.onLayoutFinished(
                    PrintDocumentInfo.Builder("price-label.pdf")
                        .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT)
                        .setPageCount(1)
                        .build(),
                    true,
                )
            }

            override fun onWrite(
                pages: Array<out PageRange>,
                destination: ParcelFileDescriptor,
                cancellationSignal: CancellationSignal,
                callback: WriteResultCallback,
            ) {
                try {
                    val document = PdfDocument()
                    val page = document.startPage(PdfDocument.PageInfo.Builder(288, 160, 1).create())
                    val paint = Paint().apply {
                        color = Color.BLACK
                        textSize = 18f
                    }
                    page.canvas.drawText(name, 16f, 48f, paint)
                    paint.textSize = 14f
                    page.canvas.drawText(barcode, 16f, 84f, paint)
                    paint.textSize = 22f
                    page.canvas.drawText("$price IQD", 16f, 124f, paint)
                    document.finishPage(page)
                    FileOutputStream(destination.fileDescriptor).use { document.writeTo(it) }
                    document.close()
                    callback.onWriteFinished(arrayOf(PageRange.ALL_PAGES))
                } catch (error: Exception) {
                    callback.onWriteFailed(error.message)
                }
            }
        }
        manager.print("Price labels", adapter, null)
        return "The print sheet is open."
    }
}
