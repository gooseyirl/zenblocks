package com.gooseco.zenblocks.ui

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.os.SystemClock
import android.util.AttributeSet
import android.view.View
import com.gooseco.zenblocks.game.Scene
import kotlin.math.PI
import kotlin.math.sin
import kotlin.random.Random

/**
 * The scene's quiet ambient layer, drawn over the background colour and
 * behind everything else: rising motes at dawn, light rain, fireflies in the
 * forest, falling snow, or twinkling stars at night. Changing scene fades the
 * old effect out while the new one fades in. Nothing is drawn when
 * [ambient] is null (a fixed background colour) or animations are off.
 */
class SceneView @JvmOverloads constructor(
    context: Context, attrs: AttributeSet? = null,
) : View(context, attrs) {

    private val density = resources.displayMetrics.density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { strokeCap = Paint.Cap.ROUND }

    /** One effect and how visible it is (0..1). */
    private class Layer(val ambient: Scene.Ambient, val particles: List<Particle>) {
        var strength = 0f
    }

    /** Positions are fractions of the view (0..1); speeds are per second. */
    private class Particle(
        var x: Float, var y: Float, val size: Float, val speed: Float,
        val phase: Float, val alpha: Float,
    )

    private val layers = mutableListOf<Layer>()
    private var lastFrame = 0L

    var ambient: Scene.Ambient? = null
        private set

    /** Shows [newAmbient], cross-fading from whatever was showing. Null fades everything out. */
    fun setAmbient(newAmbient: Scene.Ambient?, fade: Boolean = true) {
        if (newAmbient == ambient && layers.isNotEmpty()) return
        ambient = newAmbient
        if (newAmbient != null && layers.none { it.ambient == newAmbient }) {
            layers += Layer(newAmbient, makeParticles(newAmbient))
        }
        if (!fade || !animationsOn()) layers.forEach { it.strength = if (it.ambient == newAmbient) 1f else 0f }
        layers.removeAll { it.strength == 0f && it.ambient != newAmbient }
        lastFrame = 0L
        invalidate()
    }

    private fun animationsOn(): Boolean =
        android.os.Build.VERSION.SDK_INT < 26 || ValueAnimator.areAnimatorsEnabled()

    private fun makeParticles(a: Scene.Ambient): List<Particle> {
        val r = Random.Default
        val count = when (a) {
            Scene.Ambient.MOTES -> 26
            Scene.Ambient.RAIN -> 60
            Scene.Ambient.FIREFLIES -> 16
            Scene.Ambient.SNOW -> 46
            Scene.Ambient.STARS -> 70
        }
        return List(count) {
            Particle(
                x = r.nextFloat(), y = r.nextFloat(),
                size = 0.5f + r.nextFloat(),
                speed = 0.5f + r.nextFloat() * 0.5f,
                phase = r.nextFloat() * 2f * PI.toFloat(),
                alpha = 0.4f + r.nextFloat() * 0.6f,
            )
        }
    }

    override fun onDraw(canvas: Canvas) {
        if (layers.isEmpty() || !animationsOn()) return
        val now = SystemClock.uptimeMillis()
        val dt = if (lastFrame == 0L) 0f else ((now - lastFrame) / 1000f).coerceAtMost(0.1f)
        lastFrame = now
        val t = now / 1000f

        // Cross-fade: about 2.5 seconds between scenes.
        layers.forEach { l ->
            val target = if (l.ambient == ambient) 1f else 0f
            l.strength = if (l.strength < target) (l.strength + dt / 2.5f).coerceAtMost(target)
            else (l.strength - dt / 2.5f).coerceAtLeast(target)
        }
        layers.removeAll { it.strength == 0f && it.ambient != ambient }

        for (l in layers) draw(canvas, l, t, dt)
        if (layers.isNotEmpty()) postInvalidateOnAnimation()
    }

    private fun draw(canvas: Canvas, layer: Layer, t: Float, dt: Float) {
        val w = width.toFloat()
        val h = height.toFloat()
        val s = layer.strength
        paint.style = Paint.Style.FILL
        for (p in layer.particles) {
            when (layer.ambient) {
                Scene.Ambient.MOTES -> {
                    // Warm dust rising slowly through morning light.
                    p.y -= dt * 0.018f * p.speed
                    if (p.y < -0.02f) { p.y = 1.02f; p.x = Random.nextFloat() }
                    val x = p.x + 0.012f * sin(t * 0.4f + p.phase)
                    val glow = 0.5f + 0.5f * sin(t * 0.8f + p.phase)
                    paint.color = 0xFFFFD9A8.toInt()
                    paint.alpha = (s * p.alpha * (0.10f + 0.22f * glow) * 255).toInt()
                    canvas.drawCircle(x * w, p.y * h, (1.2f + 1.6f * p.size) * density, paint)
                }
                Scene.Ambient.RAIN -> {
                    // Light, slanted rain: thin and faint so it never distracts.
                    p.y += dt * 0.55f * p.speed
                    p.x += dt * 0.06f * p.speed
                    if (p.y > 1.05f) { p.y = -0.05f; p.x = Random.nextFloat() * 1.1f - 0.1f }
                    val len = (10f + 10f * p.size) * density
                    paint.color = 0xFFBFD3EA.toInt()
                    paint.alpha = (s * p.alpha * 0.16f * 255).toInt()
                    paint.strokeWidth = 1.1f * density
                    canvas.drawLine(p.x * w, p.y * h, p.x * w - len * 0.11f, p.y * h - len, paint)
                }
                Scene.Ambient.FIREFLIES -> {
                    // Fireflies wander and glow softly on and off.
                    val x = p.x + 0.05f * sin(t * 0.13f * p.speed + p.phase)
                    val y = p.y + 0.04f * sin(t * 0.17f * p.speed + p.phase * 1.7f)
                    val glow = ((sin(t * 0.9f * p.speed + p.phase) + 1f) / 2f).let { it * it * it }
                    paint.color = 0xFFE4F29A.toInt()
                    paint.alpha = (s * glow * 0.12f * 255).toInt()
                    canvas.drawCircle(x * w, y * h, 7f * density, paint)
                    paint.alpha = (s * glow * 0.75f * 255).toInt()
                    canvas.drawCircle(x * w, y * h, 1.6f * density, paint)
                }
                Scene.Ambient.SNOW -> {
                    // Snow drifting down, swaying a little.
                    p.y += dt * 0.035f * p.speed
                    if (p.y > 1.02f) { p.y = -0.02f; p.x = Random.nextFloat() }
                    val x = p.x + 0.015f * sin(t * 0.5f * p.speed + p.phase)
                    paint.color = 0xFFFFFFFF.toInt()
                    paint.alpha = (s * p.alpha * 0.32f * 255).toInt()
                    canvas.drawCircle(x * w, p.y * h, (1f + 1.6f * p.size) * density, paint)
                }
                Scene.Ambient.STARS -> {
                    // Still stars, each twinkling at its own slow pace.
                    val twinkle = 0.55f + 0.45f * sin(t * 0.7f * p.speed + p.phase)
                    paint.color = 0xFFF3EFE6.toInt()
                    paint.alpha = (s * p.alpha * twinkle * 0.5f * 255).toInt()
                    canvas.drawCircle(p.x * w, p.y * h, (0.6f + 0.8f * p.size) * density, paint)
                }
            }
        }
    }
}
