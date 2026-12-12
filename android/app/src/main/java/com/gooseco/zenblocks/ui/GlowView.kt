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
 * A soft, slowly breathing glow drawn behind the level progress bar when the
 * level's pieces are all placed (the next clear finishes the level). The view
 * is laid out [GLOW_DP] larger than the bar on every side.
 */
class GlowView @JvmOverloads constructor(
    context: Context, attrs: AttributeSet? = null,
) : View(context, attrs) {

    private val density = resources.displayMetrics.density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = ContextCompat.getColor(context, R.color.accent)
        maskFilter = BlurMaskFilter(GLOW_DP * 0.75f * density, BlurMaskFilter.Blur.NORMAL)
    }
    private val rect = RectF()
    private var animator: ValueAnimator? = null

    init {
        // BlurMaskFilter needs a software layer on older Android versions.
        setLayerType(LAYER_TYPE_SOFTWARE, null)
        alpha = 0f
        visibility = INVISIBLE
    }

    /** Fades the glow in (and starts it breathing) or out. */
    fun setGlowing(on: Boolean) {
        if (on == (animator != null)) return
        animator?.cancel()
        animator = null
        animate().cancel()
        if (on) {
            visibility = VISIBLE
            animator = ValueAnimator.ofFloat(0f, 1f).apply {
                duration = 1800
                repeatMode = ValueAnimator.REVERSE
                repeatCount = ValueAnimator.INFINITE
                interpolator = AccelerateDecelerateInterpolator()
                addUpdateListener { alpha = 0.35f + 0.4f * (it.animatedValue as Float) }
                start()
            }
        } else {
            animate().alpha(0f).setDuration(300).withEndAction { visibility = INVISIBLE }.start()
        }
    }

    override fun onDetachedFromWindow() {
        animator?.cancel()
        animator = null
        super.onDetachedFromWindow()
    }

    override fun onDraw(canvas: Canvas) {
        val inset = GLOW_DP * density
        rect.set(inset, inset, width - inset, height - inset)
        val r = 4 * density
        canvas.drawRoundRect(rect, r, r, paint)
    }

    companion object {
        const val GLOW_DP = 8f
    }
}
