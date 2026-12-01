package com.follow.clash.service.modules

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.drawable.Icon

internal class FeedbackIcons {
    private val countdown = mutableMapOf<Int, Icon>()

    fun countdown(seconds: Int): Icon = countdown.getOrPut(seconds) {
        val bitmap = Bitmap.createBitmap(96, 96, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val ring = RectF(12f, 12f, 84f, 84f)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 7f
            strokeCap = Paint.Cap.ROUND
            color = Color.WHITE
            alpha = 64
        }
        canvas.drawOval(ring, paint)
        paint.alpha = 255
        if (seconds > 0) canvas.drawArc(ring, -90f, 36f * seconds, false, paint)
        paint.style = Paint.Style.FILL
        paint.typeface = Typeface.DEFAULT_BOLD
        paint.textAlign = Paint.Align.CENTER
        paint.textSize = 38f
        canvas.drawText(seconds.toString(), 48f, 48f - (paint.ascent() + paint.descent()) / 2, paint)
        Icon.createWithBitmap(bitmap)
    }
}
