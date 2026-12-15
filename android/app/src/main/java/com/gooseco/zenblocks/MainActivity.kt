package com.gooseco.zenblocks

import android.animation.ValueAnimator
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import android.view.animation.AccelerateDecelerateInterpolator
import android.view.animation.DecelerateInterpolator
import android.view.animation.OvershootInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.core.graphics.ColorUtils
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.updatePadding
import com.gooseco.zenblocks.audio.SoundFx
import com.gooseco.zenblocks.audio.SoundFx.SoundSet
import com.gooseco.zenblocks.databinding.ActivityMainBinding
import com.gooseco.zenblocks.databinding.DialogSettingsBinding
import com.gooseco.zenblocks.game.BackgroundCycle
import com.gooseco.zenblocks.game.GameSave
import com.gooseco.zenblocks.game.GameState
import com.gooseco.zenblocks.game.MoveResult
import com.gooseco.zenblocks.game.Scene
import com.gooseco.zenblocks.settings.Prefs
import com.gooseco.zenblocks.ui.GameView
import com.gooseco.zenblocks.ui.GlowView
import com.google.android.material.bottomsheet.BottomSheetBehavior
import com.google.android.material.bottomsheet.BottomSheetDialog
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import java.text.NumberFormat
import kotlin.math.min
import kotlin.random.Random

class MainActivity : AppCompatActivity(), GameView.Listener {

    private lateinit var binding: ActivityMainBinding
    private lateinit var prefs: Prefs
    private lateinit var sounds: SoundFx
    private lateinit var game: GameState
    private val numbers: NumberFormat = NumberFormat.getIntegerInstance()

    /** When the play-time clock last started (elapsedRealtime), or 0 while paused. */
    private var clockStart = 0L

    private val background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, intArrayOf(0, 0))
    private var shownPhase = 0f
    private var backgroundAnimator: ValueAnimator? = null

    /** The scene showing, and the one it is fading from ([sceneMix] 0 = old, 1 = new). */
    private var scene = Scene.DAWN
    private var previousScene = Scene.DAWN
    private var sceneMix = 1f
    private var sceneAnimator: ValueAnimator? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        binding = ActivityMainBinding.inflate(layoutInflater)
        setContentView(binding.root)

        ViewCompat.setOnApplyWindowInsetsListener(binding.root) { v, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            v.updatePadding(left = bars.left, top = bars.top, right = bars.right, bottom = bars.bottom)
            insets
        }

        prefs = Prefs(this)
        sounds = SoundFx(this, SoundSet.byIndex(prefs.soundSet)).also { it.enabled = prefs.soundOn }

        binding.root.background = background
        shownPhase = prefs.backgroundPhase
        scene = Scene.forLevels(prefs.statLevels)
        previousScene = scene
        binding.sceneView.setAmbient(if (prefs.backgroundStatic >= 0) null else scene.ambient, fade = false)
        applyBackground()

        game = GameSave.decode(prefs.savedGame) ?: GameState.newGame(length = prefs.levelLength)
        binding.gameView.listener = this
        binding.gameView.game = game

        binding.settingsButton.setOnClickListener { showSettings() }
        binding.nextLevelButton.setOnClickListener { nextLevel() }
        binding.stopButton.setOnClickListener { stopPlaying() }
        binding.breathOverlay.setOnClickListener { endBreath() }
        binding.welcomeSettingsButton.setOnClickListener { showSettings() }
        binding.welcomeButton.setOnClickListener {
            if (closingAfterGoodbye) {
                // The player has chosen to stop: save and leave. Next time the app
                // opens on the welcome screen again.
                stopClock()
                save()
                finishAndRemoveTask()
            } else {
                hideWelcome()
            }
        }

        // Stats began in 1.2: count levels already cleared, the rest starts at zero.
        if (!prefs.hasStats) prefs.statLevels = game.level - 1 + (if (game.isLevelComplete) 1 else 0)

        updateHud()
        if (savedInstanceState == null) {
            binding.content.visibility = View.INVISIBLE
            showWelcome(goodbye = null)
        }
        else if (game.isLevelComplete) showLevelComplete(animate = false)
    }

    override fun onResume() {
        super.onResume()
        // The level clock only runs while the game itself is on screen.
        clockStart = if (welcomeShowing) 0L else SystemClock.elapsedRealtime()
    }

    override fun onPause() {
        super.onPause()
        stopClock()
        save()
    }

    override fun onDestroy() {
        super.onDestroy()
        backgroundAnimator?.cancel()
        sceneAnimator?.cancel()
        sounds.release()
    }

    /** Adds the time since the clock started to the level, and restarts it. */
    private fun tickClock() {
        if (clockStart == 0L) return
        val now = SystemClock.elapsedRealtime()
        if (!game.isLevelComplete) pendingPlayMs += now - clockStart
        game.addPlayTime(now - clockStart)
        clockStart = now
    }

    private fun stopClock() {
        tickClock()
        clockStart = 0L
    }

    /** Play time not yet added to [Prefs.statPlayMs]; written with each save. */
    private var pendingPlayMs = 0L

    private fun save() {
        prefs.savedGame = GameSave.encode(game)
        if (pendingPlayMs > 0) {
            prefs.statPlayMs += pendingPlayMs
            pendingPlayMs = 0
        }
    }

    // ---------------------------------------------------------------- GameView.Listener

    override fun onPickUp() {
        sounds.pickUp()
    }

    override fun onDropBack() {
        sounds.dropBack()
    }

    override fun onBeforeMove() {
        // Count the time up to this move, so the last piece's time is in the level's total.
        tickClock()
    }

    override fun onMove(result: MoveResult) {
        prefs.statBlocks += 1
        if (result.placement.lines > 0) prefs.statLines += result.placement.lines
        if (result.levelComplete) prefs.statLevels += 1
        sounds.place()
        haptic(HapticFeedbackConstants.KEYBOARD_TAP)
        val lines = result.placement.lines
        if (lines > 0) {
            sounds.clear(lines)
            binding.gameView.postDelayed({
                haptic(if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.CONTEXT_CLICK)
            }, 100)
            shiftBackground(lines * BackgroundCycle.STEP_PER_LINE, 900)
        }
        if (result.boardCleared) sounds.boardClear()
        updateHud()
        // Save after every move: a killed app (or force stop) doesn't always get onPause.
        save()
        if (result.levelComplete) {
            sounds.levelComplete()
            binding.gameView.postDelayed({
                if (prefs.breathingOn) showBreath() else showLevelComplete(animate = true)
            }, 1100)
        }
    }

    private fun haptic(type: Int) {
        if (prefs.hapticsOn) binding.gameView.performHapticFeedback(type)
    }

    // ---------------------------------------------------------------- background

    /** Moves the shifting background on by [by] of its cycle, easing over [ms]. */
    private fun shiftBackground(by: Float, ms: Long) {
        val target = BackgroundCycle.advance(prefs.backgroundPhase, by)
        prefs.backgroundPhase = target
        if (prefs.backgroundStatic >= 0) return
        val from = shownPhase
        var distance = target - from
        if (distance < 0) distance += 1f // always travel forwards round the cycle
        backgroundAnimator?.cancel()
        backgroundAnimator = ValueAnimator.ofFloat(0f, distance).apply {
            duration = ms
            interpolator = DecelerateInterpolator()
            addUpdateListener {
                shownPhase = BackgroundCycle.advance(from, it.animatedValue as Float)
                applyBackground()
            }
            start()
        }
    }

    /** The top colour the background is showing right now. */
    private fun currentBackgroundColor(): Int {
        val static = prefs.backgroundStatic
        if (static in BackgroundCycle.colors.indices) return BackgroundCycle.colors[static]
        val now = scene.colorAt(shownPhase)
        return if (sceneMix >= 1f) now else BackgroundCycle.blend(previousScene.colorAt(shownPhase), now, sceneMix)
    }

    /** Moves to the scene for the levels cleared so far, fading colour and ambience across. */
    private fun updateScene() {
        val next = Scene.forLevels(prefs.statLevels)
        if (next == scene) return
        previousScene = scene
        scene = next
        if (prefs.backgroundStatic >= 0) return
        binding.sceneView.setAmbient(next.ambient)
        sceneAnimator?.cancel()
        sceneAnimator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 2500
            interpolator = AccelerateDecelerateInterpolator()
            addUpdateListener {
                sceneMix = it.animatedValue as Float
                applyBackground()
            }
            start()
        }
    }

    private fun applyBackground() {
        val top = currentBackgroundColor()
        val bottom = ColorUtils.blendARGB(top, Color.WHITE, 0.09f)
        background.colors = intArrayOf(top, bottom)
        binding.gameView.setSurfaceColor(top)
        settingsSheet?.matchBackground(top)
    }

    // ---------------------------------------------------------------- HUD and levels

    private fun updateHud() {
        binding.scoreText.text = numbers.format(game.levelScore)
        binding.bestText.text = numbers.format(maxOf(game.bestLevelScore, game.levelScore))
        binding.levelProgress.max = game.piecesPerLevel
        binding.levelProgress.setProgressCompat(minOf(game.placedInLevel, game.piecesPerLevel), true)
        val filled = minOf(game.placedInLevel, game.piecesPerLevel).toFloat() / game.piecesPerLevel
        binding.levelProgress.setIndicatorColor(
            ColorUtils.blendARGB(
                ContextCompat.getColor(this, R.color.progress_start),
                ContextCompat.getColor(this, R.color.accent),
                filled,
            ),
        )
        binding.progressGlow.setLevel(
            when {
                game.isFinishing -> GlowView.FULL
                !game.isLevelComplete && filled >= 0.9f -> GlowView.SOFT
                else -> GlowView.OFF
            },
        )
        binding.progressText.text =
            if (game.isFinishing) getString(R.string.pieces_finishing)
            else getString(R.string.pieces_progress, minOf(game.placedInLevel, game.piecesPerLevel), game.piecesPerLevel)
    }

    /**
     * Call after writing [Prefs.levelLength]. A level in progress starts again
     * fresh at the new length; a finished one uses it for the next level.
     */
    fun onLevelLengthChanged() {
        val length = prefs.levelLength
        if (length != game.piecesPerLevel && !game.isLevelComplete) {
            game.restartLevel(length)
            clockStart = if (welcomeShowing) 0L else SystemClock.elapsedRealtime()
            save()
            binding.gameView.onNewLevel()
        }
        updateHud()
    }

    private fun showLevelComplete(animate: Boolean) {
        if (!game.isLevelComplete || isFinishing) return
        binding.levelCompleteTitle.setText(R.string.level_complete_title)
        binding.levelCompleteStats.text = getString(
            R.string.level_complete_stats, numbers.format(game.levelScore), game.linesInLevel,
        )
        binding.levelCompleteTime.text = getString(R.string.level_complete_time, formatTime(game.levelTimeMs))
        sizeCard()
        val overlay = binding.levelOverlay
        overlay.visibility = View.VISIBLE
        if (animate) {
            overlay.alpha = 0f
            overlay.animate().alpha(1f).setDuration(300).start()
            binding.levelCard.scaleX = 0.85f
            binding.levelCard.scaleY = 0.85f
            binding.levelCard.animate().scaleX(1f).scaleY(1f)
                .setInterpolator(OvershootInterpolator(1.6f)).setDuration(420).start()
        }
    }

    // ---------------------------------------------------------------- breathing pause

    private var breathing = false

    /**
     * One slow breath between the level's end and the level card: the circle
     * grows as you breathe in and shrinks as you breathe out. Tap to skip.
     */
    private fun showBreath() {
        if (!game.isLevelComplete || isFinishing || breathing) return
        breathing = true
        val overlay = binding.breathOverlay
        val circle = binding.breathCircle
        overlay.alpha = 0f
        overlay.visibility = View.VISIBLE
        overlay.animate().alpha(1f).setDuration(600).start()
        circle.scaleX = 0.5f
        circle.scaleY = 0.5f
        binding.breathText.setText(R.string.breath_in)
        binding.breathText.alpha = 1f
        circle.animate().scaleX(1f).scaleY(1f).setStartDelay(400).setDuration(BREATH_IN_MS)
            .setInterpolator(AccelerateDecelerateInterpolator())
            .withEndAction {
                if (!breathing) return@withEndAction
                binding.breathText.animate().alpha(0f).setDuration(300).withEndAction {
                    binding.breathText.setText(R.string.breath_out)
                    binding.breathText.animate().alpha(1f).setDuration(400).start()
                }.start()
                circle.animate().scaleX(0.5f).scaleY(0.5f).setStartDelay(300).setDuration(BREATH_OUT_MS)
                    .setInterpolator(AccelerateDecelerateInterpolator())
                    .withEndAction { endBreath() }
                    .start()
            }
            .start()
    }

    private fun endBreath() {
        if (!breathing) return
        breathing = false
        binding.breathCircle.animate().cancel()
        binding.breathText.animate().cancel()
        binding.breathOverlay.animate().cancel()
        binding.breathOverlay.animate().alpha(0f).setDuration(400).withEndAction {
            binding.breathOverlay.visibility = View.GONE
            binding.breathOverlay.alpha = 1f
        }.start()
        showLevelComplete(animate = true)
    }

    /** The player stops after a level: back to the calm opening screen, with a goodbye. */
    private fun stopPlaying() {
        val goodbyes = resources.getStringArray(R.array.goodbyes)
        val last = prefs.lastGoodbye
        val pick = if (last !in goodbyes.indices) Random.nextInt(goodbyes.size)
        else Random.nextInt(goodbyes.size - 1).let { if (it >= last) it + 1 else it }
        prefs.lastGoodbye = pick
        showWelcome(goodbye = goodbyes[pick])
    }

    // ---------------------------------------------------------------- welcome

    private val welcomeShowing: Boolean get() = binding.welcomeOverlay.visibility == View.VISIBLE

    /** True when the welcome screen is showing a goodbye, so its button closes the app. */
    private var closingAfterGoodbye = false

    /**
     * The quiet opening screen: logo, name, a gentle question and one button.
     * With [goodbye] it is the closing screen instead: the message and "Close app".
     */
    private fun showWelcome(goodbye: String?) {
        stopClock()
        save()
        closingAfterGoodbye = goodbye != null
        // Continue only for a level in progress. A finished level was already
        // wrapped up, so the button starts a fresh one.
        val hasGame = game.placedInLevel > 0 && !game.isLevelComplete
        binding.welcomeMessage.text = goodbye ?: getString(R.string.welcome_prompt)
        binding.welcomeButton.setText(
            when {
                goodbye != null -> R.string.close_app
                hasGame -> R.string.welcome_continue
                else -> R.string.welcome_begin
            },
        )
        val overlay = binding.welcomeOverlay
        overlay.alpha = 1f
        overlay.visibility = View.VISIBLE
        // Everything behind fades away; the welcome's parts drift in one after another.
        listOf(binding.content, binding.levelOverlay).forEach { v ->
            if (v.visibility == View.VISIBLE) {
                v.animate().alpha(0f).setDuration(500).withEndAction {
                    v.visibility = View.INVISIBLE
                    v.alpha = 1f
                }.start()
            }
        }
        val parts = listOf(
            binding.welcomeLogo, binding.welcomeTitle, binding.welcomeMessage,
            binding.welcomeButton, binding.welcomeSettingsButton,
        )
        val first = if (goodbye != null) 400L else 150L
        parts.forEachIndexed { i, v ->
            val target = if (v === binding.welcomeSettingsButton) 0.7f else 1f
            v.alpha = 0f
            v.translationY = 8 * resources.displayMetrics.density
            v.animate().alpha(target).translationY(0f)
                .setStartDelay(first + i * 260L).setDuration(1100)
                .setInterpolator(DecelerateInterpolator()).start()
        }
        if (goodbye == null) sounds.welcome()
    }

    private fun hideWelcome() {
        if (!welcomeShowing) return
        binding.content.alpha = 0f
        binding.content.visibility = View.VISIBLE
        binding.content.animate().alpha(1f).setDuration(500).start()
        binding.welcomeOverlay.animate().alpha(0f).setDuration(400).withEndAction {
            binding.welcomeOverlay.visibility = View.GONE
            binding.welcomeOverlay.alpha = 1f
        }.start()
        clockStart = SystemClock.elapsedRealtime()
        if (game.isLevelComplete) nextLevel()
    }

    /** Keeps the card a comfortable width on tablets. */
    private fun sizeCard() {
        val maxWidth = (420 * resources.displayMetrics.density).toInt()
        val margin = (32 * resources.displayMetrics.density).toInt()
        val lp = binding.levelCard.layoutParams as ViewGroup.MarginLayoutParams
        lp.width = min(maxWidth, resources.displayMetrics.widthPixels - 2 * margin)
        binding.levelCard.layoutParams = lp
    }

    private fun nextLevel() {
        if (!game.isLevelComplete) return
        game.startNextLevel(prefs.levelLength)
        save()
        clockStart = SystemClock.elapsedRealtime()
        binding.levelOverlay.animate().alpha(0f).setDuration(220).withEndAction {
            binding.levelOverlay.visibility = View.GONE
            binding.levelOverlay.alpha = 1f
        }.start()
        // A clear change of colour for the new level, and every few levels a new scene.
        updateScene()
        shiftBackground(BackgroundCycle.STEP_PER_LEVEL, 1600)
        binding.gameView.onNewLevel()
        updateHud()
    }

    // ---------------------------------------------------------------- settings

    private fun backgroundLabels(): Array<String> = arrayOf(
        getString(R.string.background_shifting),
        getString(R.string.background_dusk), getString(R.string.background_ocean),
        getString(R.string.background_lagoon), getString(R.string.background_moss),
        getString(R.string.background_sandstone), getString(R.string.background_twilight),
    )

    /** The settings sheet while it's open, so it can follow the background colour. */
    private var settingsSheet: SettingsSheet? = null

    private class SettingsSheet(val dialog: BottomSheetDialog, val view: DialogSettingsBinding) {
        /** Tints the sheet a deeper shade of whatever colour the background is showing. */
        fun matchBackground(color: Int) {
            val surface = ColorUtils.blendARGB(color, Color.BLACK, 0.28f)
            dialog.findViewById<View>(com.google.android.material.R.id.design_bottom_sheet)
                ?.backgroundTintList = ColorStateList.valueOf(surface)
        }
    }

    private fun showSettings() {
        if (settingsSheet != null) return
        val view = DialogSettingsBinding.inflate(layoutInflater)
        val dialog = BottomSheetDialog(this)
        dialog.setContentView(view.root)
        val sheet = SettingsSheet(dialog, view)
        settingsSheet = sheet
        dialog.behavior.apply {
            state = BottomSheetBehavior.STATE_EXPANDED
            skipCollapsed = true
        }
        dialog.setOnDismissListener { if (settingsSheet === sheet) settingsSheet = null }

        // Sound and touch
        view.soundSwitch.isChecked = prefs.soundOn
        view.hapticsSwitch.isChecked = prefs.hapticsOn
        view.breathingSwitch.isChecked = prefs.breathingOn
        view.breathingSwitch.setOnCheckedChangeListener { _, on -> prefs.breathingOn = on }
        view.soundSwitch.setOnCheckedChangeListener { _, on ->
            prefs.soundOn = on
            sounds.enabled = on
            refreshSettings()
        }
        view.hapticsSwitch.setOnCheckedChangeListener { _, on ->
            prefs.hapticsOn = on
            if (on) view.hapticsSwitch.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
        }

        // Sound style: tapping a tile plays it, so the sets are easy to compare.
        soundTiles(view).forEach { (tile, set) ->
            tile.contentDescription = getString(set.label)
            tile.setOnClickListener {
                prefs.soundSet = set.ordinal
                sounds.changeSet(set)
                refreshSettings()
            }
        }

        // Background swatches: "shifting" first, then the still colours.
        val labels = backgroundLabels()
        val size = (44 * resources.displayMetrics.density).toInt()
        for (i in labels.indices) {
            val swatch = ImageView(this).apply {
                contentDescription = labels[i]
                isClickable = true
                isFocusable = true
                scaleType = ImageView.ScaleType.CENTER
                if (i == 0) {
                    setImageResource(R.drawable.ic_drift)
                    imageTintList = ColorStateList.valueOf(getColor(R.color.text_primary))
                }
                setOnClickListener {
                    prefs.backgroundStatic = i - 1
                    shownPhase = prefs.backgroundPhase
                    binding.sceneView.setAmbient(if (i == 0) scene.ambient else null)
                    applyBackground()
                    refreshSettings()
                }
            }
            val cell = FrameLayout(this).apply { addView(swatch, FrameLayout.LayoutParams(size, size, Gravity.CENTER)) }
            view.backgroundSwatches.addView(cell, LinearLayout.LayoutParams(0, size + size / 4, 1f))
        }

        // Play
        lengthPills(view).forEach { (pill, length) ->
            pill.setOnClickListener {
                prefs.levelLength = length
                onLevelLengthChanged()
                refreshSettings()
            }
        }
        view.statsRow.setOnClickListener { dialog.dismiss(); showStats() }
        view.howToPlayRow.setOnClickListener { dialog.dismiss(); showHowToPlay() }
        view.restartRow.setOnClickListener { dialog.dismiss(); confirmRestart() }

        refreshSettings()
        dialog.show()
    }

    private fun soundTiles(view: DialogSettingsBinding): List<Pair<View, SoundSet>> = listOf(
        view.soundWood to SoundSet.WOOD,
        view.soundChimes to SoundSet.CHIMES,
        view.soundBowls to SoundSet.BOWLS,
    )

    private fun lengthPills(view: DialogSettingsBinding): List<Pair<View, Int>> =
        listOf(view.lengthShort, view.lengthMedium, view.lengthLong).zip(GameState.LEVEL_LENGTHS)

    /** Brings the open settings sheet up to date with the current settings and background. */
    private fun refreshSettings() {
        val sheet = settingsSheet ?: return
        val view = sheet.view
        sheet.matchBackground(currentBackgroundColor())

        soundTiles(view).forEach { (tile, set) -> tile.isSelected = set == sounds.set }
        view.soundStyles.alpha = if (prefs.soundOn) 1f else 0.55f
        view.soundMutedHint.visibility = if (prefs.soundOn) View.GONE else View.VISIBLE

        val chosen = prefs.backgroundStatic + 1
        view.backgroundValue.text = backgroundLabels()[chosen]
        view.backgroundHint.setText(if (chosen == 0) R.string.background_shifting_hint else R.string.background_static_hint)
        val density = resources.displayMetrics.density
        for (i in 0 until view.backgroundSwatches.childCount) {
            val swatch = (view.backgroundSwatches.getChildAt(i) as ViewGroup).getChildAt(0)
            val selected = i == chosen
            swatch.background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                if (i == 0) {
                    gradientType = GradientDrawable.SWEEP_GRADIENT
                    val scenes = Scene.entries.map { it.colors[1] }
                    colors = (scenes + scenes[0]).toIntArray()
                } else {
                    setColor(BackgroundCycle.colors[i - 1])
                }
                if (selected) setStroke((2 * density).toInt(), getColor(R.color.accent))
                else setStroke((1 * density).toInt(), getColor(R.color.settings_hairline))
            }
            swatch.isSelected = selected
            val scale = if (selected) 1f else 0.82f
            swatch.animate().scaleX(scale).scaleY(scale).setDuration(220).start()
        }

        val length = prefs.levelLength
        lengthPills(view).forEach { (pill, n) -> pill.isSelected = n == length }
        view.levelLengthHint.setText(
            R.string.level_length_hint
        )

        view.restartRow.isEnabled = !game.isLevelComplete
        view.restartRow.alpha = if (game.isLevelComplete) 0.4f else 1f
    }

    private fun showStats() {
        tickClock()
        save()
        val rows = listOf(
            R.string.stats_time_played to formatDuration(prefs.statPlayMs),
            R.string.stats_levels to numbers.format(prefs.statLevels),
            R.string.stats_lines to numbers.format(prefs.statLines),
            R.string.stats_blocks to numbers.format(prefs.statBlocks),
        )
        val text = rows.joinToString("\n") { (label, value) -> "${getString(label)}:  $value" }
        MaterialAlertDialogBuilder(this)
            .setTitle(R.string.stats)
            .setMessage(text + "\n\n" + getString(R.string.stats_subtitle))
            .setPositiveButton(R.string.close, null)
            .show()
    }

    /** "2 h 15 min", "40 min" or "Under a minute". */
    private fun formatDuration(ms: Long): String {
        val minutes = ms / 60_000
        return when {
            minutes >= 60 -> getString(R.string.duration_hours_minutes, (minutes / 60).toInt(), (minutes % 60).toInt())
            minutes >= 1 -> getString(R.string.duration_minutes, minutes.toInt())
            else -> getString(R.string.duration_under_minute)
        }
    }

    private fun showHowToPlay() {
        MaterialAlertDialogBuilder(this)
            .setTitle(R.string.how_to_play)
            .setMessage(R.string.how_to_play_text)
            .setPositiveButton(R.string.ok, null)
            .show()
    }

    private fun confirmRestart() {
        if (game.isLevelComplete) return
        MaterialAlertDialogBuilder(this)
            .setMessage(R.string.restart_level_confirm)
            .setNegativeButton(R.string.cancel, null)
            .setPositiveButton(R.string.restart_level) { _, _ ->
                game.restartLevel(prefs.levelLength)
                clockStart = SystemClock.elapsedRealtime()
                save()
                binding.gameView.onNewLevel()
                updateHud()
            }
            .show()
    }

    companion object {
        const val BREATH_IN_MS = 4000L
        const val BREATH_OUT_MS = 5000L

        /** 4:32, or 1:02:10 for an hour or more. */
        fun formatTime(ms: Long): String {
            val total = ms / 1000
            val h = total / 3600
            val m = (total % 3600) / 60
            val s = total % 60
            return if (h > 0) "%d:%02d:%02d".format(h, m, s) else "%d:%02d".format(m, s)
        }
    }
}
