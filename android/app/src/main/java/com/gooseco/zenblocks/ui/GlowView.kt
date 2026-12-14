package com.gooseco.zenblocks.ui

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.util.AttributeSet
import android.view.View
import android.view.animation.AccelerateDecelerateInterpolator
import androidx.core.content.ContextCompat
import com.gooseco.zenblocks.R

/**
 * A soft, slowly breathing glow drawn behind the level progress bar. It has
 * two strengths: [SOFT] once the level is nearly done (90% of its pieces) and
 * [FULL] once every piece is placed (the next clear finishes the level). The
 * view is laid out [GLOW_DP] larger than the bar on every side.
 */
class GlowView @JvmOverloads constructor(
    context: Context, attrs: AttributeSet? = null,
) : View(context, attrs) {

    private val density = resources.displayMetrics.density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = ContextCompat.getColor(context, R.color.accent)
    }
    private val rect = RectF()
    private var animator: ValueAnimator? = null
    private var level = OFF

    init {
        // BlurMaskFilter needs a software layer on older Android versions.
        setLayerType(LAYER_TYPE_SOFTWARE, null)
        alpha = 0f
        visibility = INVISIBLE
    }

    /** [OFF], [SOFT] or [FULL]. Fades between them; the glow breathes while on. */
    fun setLevel(newLevel: Int) {
        if (newLevel == level) return
        level = newLevel
        animator?.cancel()
        animator = null
        animate().cancel()
        if (newLevel == OFF) {
            animate().alpha(0f).setDuration(300).withEndAction { visibility = INVISIBLE }.start()
            return
        }
        val full = newLevel == FULL
        // A wider, brighter halo at full; a faint one when nearly there.
        paint.maskFilter = BlurMaskFilter((if (full) 11f else 6f) * density, BlurMaskFilter.Blur.NORMAL)
        val low = if (full) 0.55f else 0.14f
        val high = if (full) 1f else 0.34f
        val from = alpha
        visibility = VISIBLE
        invalidate()
        animator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = if (full) 1800 else 2600
            repeatMode = ValueAnimator.REVERSE
            repeatCount = ValueAnimator.INFINITE
            interpolator = AccelerateDecelerateInterpolator()
            addUpdateListener {
                val breath = low + (high - low) * (it.animatedValue as Float)
                // Ease in from wherever the glow was during the first breath.
                val t = (it.currentPlayTime / duration.toFloat()).coerceAtMost(1f)
                alpha = from + (breath - from) * t
            }
            start()
        }
    }

    override fun onDetachedFromWindow() {
        animator?.cancel()
        animator = null
        super.onDetachedFromWindow()
    }

    override fun onDraw(canvas: Canvas) {
        // At full strength the glowing shape is a little larger than the bar.
        val inset = (GLOW_DP - if (level == FULL) 2f else 0f) * density
        rect.set(inset, inset, width - inset, height - inset)
        val r = 4 * density
        canvas.drawRoundRect(rect, r, r, paint)
    }

    companion object {
        const val GLOW_DP = 14f
        const val OFF = 0
        const val SOFT = 1
        const val FULL = 2
    }
}
