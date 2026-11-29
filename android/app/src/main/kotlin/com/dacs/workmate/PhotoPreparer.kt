package com.dacs.workmate

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import androidx.exifinterface.media.ExifInterface
import java.io.File

/** Longest edge and quality of a filed attendance photo (DACS Attendance PhotoStore). */
private const val MAX_EDGE_PX = 1600
private const val JPEG_QUALITY = 80

/**
 * Turns a fresh capture into the file that gets uploaded: upright, caption
 * burned in (it must survive export and download), compressed to ~300 KB,
 * app-private. Ported from DACS Attendance PhotoStore.prepare.
 */
object PhotoPreparer {

    /**
     * [logo] is the company mark, stamped top-left on every CAPTIONED photo
     * (attendance only). Null (asset missing) files the photo without it:
     * a logo never stops an attendance record.
     */
    fun prepare(source: File, target: File, caption: String, mirror: Boolean = false, logo: Bitmap? = null) {
        val decoded = decodeUpright(source)
        // The front camera is filed AS PREVIEWED (mirrored), as DACS Attendance
        // files it: the worker approves the mirror image, so the record matches it.
        val upright = if (mirror) mirrored(decoded) else decoded
        val scaled = scaleToBudget(upright)
        if (scaled !== upright) upright.recycle()
        // An empty caption (a request photo, 1a-3) leaves the image clean: no band, no logo.
        if (caption.isNotEmpty()) drawStamp(scaled, caption, logo)
        target.parentFile?.mkdirs()
        try {
            target.outputStream().use { out ->
                val ok = scaled.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, out)
                check(ok) { "JPEG encode failed" }
            }
        } catch (t: Throwable) {
            // Keep the raw source (the only evidence); never leave a partial file behind.
            target.delete()
            throw t
        } finally {
            scaled.recycle()
        }
        // The raw capture has no caption and must never be the thing that is sent.
        source.delete()
    }

    /** EXIF rotation AND mirror (front camera), sampled so the full-size bitmap never exists. */
    private fun decodeUpright(source: File): Bitmap {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(source.absolutePath, bounds)
        val bitmap = BitmapFactory.decodeFile(
            source.absolutePath,
            BitmapFactory.Options().apply {
                inMutable = true
                inSampleSize = photoSampleSize(bounds.outWidth, bounds.outHeight, MAX_EDGE_PX)
            }
        ) ?: error("Could not decode captured photo")

        val exif = ExifInterface(source.absolutePath)
        val degrees = exif.rotationDegrees
        val flipped = exif.isFlipped
        if (degrees == 0 && !flipped) return bitmap

        // Flip FIRST, then rotate: the order rotationDegrees assumes.
        val matrix = Matrix().apply {
            if (flipped) postScale(-1f, 1f)
            postRotate(degrees.toFloat())
        }
        val rotated = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
        if (rotated !== bitmap) bitmap.recycle()
        return rotated
    }

    /** Flips an already-upright bitmap left to right. */
    private fun mirrored(bitmap: Bitmap): Bitmap {
        val flipped = Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, Matrix().apply { postScale(-1f, 1f) }, true)
        if (flipped !== bitmap) bitmap.recycle()
        return flipped
    }

    private fun scaleToBudget(bitmap: Bitmap): Bitmap {
        val longest = maxOf(bitmap.width, bitmap.height)
        if (longest <= MAX_EDGE_PX) return bitmap
        val factor = MAX_EDGE_PX.toFloat() / longest
        return Bitmap.createScaledBitmap(bitmap, (bitmap.width * factor).toInt(), (bitmap.height * factor).toInt(), true)
    }

    /**
     * The stamp card, top-left — the same card the camera and "Is this photo
     * clear?" show: [logo] | project / date · time, dark text on white. The
     * text shrinks until the WHOLE card fits across the photo (the time must
     * never be lost off the edge). No logo: the same card without it.
     */
    private fun drawStamp(bitmap: Bitmap, caption: String, logo: Bitmap?) {
        val canvas = Canvas(bitmap)
        val short = minOf(bitmap.width, bitmap.height).toFloat()
        val margin = short * 0.035f
        val pad = short * 0.024f
        val gap = short * 0.022f
        val divider = maxOf(2f, short * 0.0015f)
        val logoHeight = if (logo != null) short * 0.08f else 0f
        val logoWidth = if (logo != null) logoHeight * logo.width / logo.height else 0f
        val logoBlock = if (logo != null) logoWidth + gap * 2 + divider else 0f

        val (name, stamp) = splitCaption(caption)
        val stampRatio = 0.82f
        val namePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(27, 27, 25)
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
        }
        val stampPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.rgb(74, 74, 80)
            typeface = Typeface.MONOSPACE
        }
        fun textWidth(size: Float): Float {
            namePaint.textSize = size
            stampPaint.textSize = size * stampRatio
            return maxOf(namePaint.measureText(name), if (stamp.isEmpty()) 0f else stampPaint.measureText(stamp))
        }
        val nameSize = fitTextSize(
            preferred = short * 0.04f,
            maxWidth = bitmap.width - margin * 2 - pad * 2 - logoBlock,
            measure = ::textWidth
        )
        val textW = textWidth(nameSize)
        val lineGap = nameSize * 0.18f
        val textH = nameSize + if (stamp.isEmpty()) 0f else lineGap + nameSize * stampRatio
        val contentH = maxOf(logoHeight, textH)

        val card = RectF(margin, margin, margin + pad * 2 + logoBlock + textW, margin + pad * 2 + contentH)
        canvas.drawRoundRect(card, pad * 1.1f, pad * 1.1f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE })

        var x = card.left + pad
        val midY = card.top + pad + contentH / 2
        if (logo != null) {
            val dest = RectF(x, midY - logoHeight / 2, x + logoWidth, midY + logoHeight / 2)
            canvas.drawBitmap(logo, null, dest, Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG))
            x += logoWidth + gap
            canvas.drawRect(
                x, midY - logoHeight / 2, x + divider, midY + logoHeight / 2,
                Paint().apply { color = Color.rgb(230, 231, 225) }
            )
            x += divider + gap
        }
        // Baselines from each font's own ascent, so the lines sit centred on the logo.
        val top = midY - textH / 2
        namePaint.textSize = nameSize
        canvas.drawText(name, x, top - namePaint.fontMetrics.ascent, namePaint)
        if (stamp.isNotEmpty()) {
            stampPaint.textSize = nameSize * stampRatio
            canvas.drawText(stamp, x, top + nameSize + lineGap - stampPaint.fontMetrics.ascent, stampPaint)
        }
    }
}
