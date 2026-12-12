package com.gooseco.zenblocks

import android.animation.ValueAnimator
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import android.view.animation.DecelerateInterpolator
import android.view.animation.OvershootInterpolator
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.core.graphics.ColorUtils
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
import com.gooseco.zenblocks.settings.Prefs
import com.gooseco.zenblocks.ui.GameView
import com.google.android.material.dialog.MaterialAlertDialogBuilder
import java.text.NumberFormat
import kotlin.math.min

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
        applyBackground()

        game = GameSave.decode(prefs.savedGame) ?: GameState.newGame(length = prefs.levelLength)
        binding.gameView.listener = this
        binding.gameView.game = game

        binding.settingsButton.setOnClickListener { showSettings() }
        binding.nextLevelButton.setOnClickListener { nextLevel() }

        updateHud()
        if (game.isLevelComplete) showLevelComplete(animate = false)
    }

    override fun onResume() {
        super.onResume()
        clockStart = SystemClock.elapsedRealtime()
    }

    override fun onPause() {
        super.onPause()
        stopClock()
        save()
    }

    override fun onDestroy() {
        super.onDestroy()
        backgroundAnimator?.cancel()
        sounds.release()
    }

    /** Adds the time since the clock started to the level, and restarts it. */
    private fun tickClock() {
        if (clockStart == 0L) return
        val now = SystemClock.elapsedRealtime()
        game.addPlayTime(now - clockStart)
        clockStart = now
    }

    private fun stopClock() {
        tickClock()
        clockStart = 0L
    }

    private fun save() {
        prefs.savedGame = GameSave.encode(game)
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
        sounds.place()
        haptic(HapticFeedbackConstants.KEYBOARD_TAP)
        val lines = result.placement.lines
        if (lines > 0) {
            sounds.clear(lines, result.combo)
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
            binding.gameView.postDelayed({ showLevelComplete(animate = true) }, 1100)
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

    private fun applyBackground() {
        val static = prefs.backgroundStatic
        val top = if (static in BackgroundCycle.colors.indices) BackgroundCycle.colors[static]
        else BackgroundCycle.colorAt(shownPhase)
        val bottom = ColorUtils.blendARGB(top, Color.WHITE, 0.09f)
        background.colors = intArrayOf(top, bottom)
        binding.gameView.setSurfaceColor(top)
    }

    // ---------------------------------------------------------------- HUD and levels

    private fun updateHud() {
        binding.levelText.text = getString(R.string.level_title, game.level)
        binding.scoreText.text = numbers.format(game.levelScore)
        binding.bestText.text = numbers.format(maxOf(game.bestLevelScore, game.levelScore))
        binding.levelProgress.max = game.piecesPerLevel
        binding.levelProgress.setProgressCompat(game.placedInLevel, true)
        binding.progressText.text = getString(R.string.pieces_progress, game.placedInLevel, game.piecesPerLevel)
    }

    /**
     * Call after writing [Prefs.levelLength]. The new length starts with the next
     * level, or straight away if nothing has been placed in this one yet.
     */
    fun onLevelLengthChanged() {
        val length = prefs.levelLength
        if (length != game.piecesPerLevel && game.placedInLevel == 0 && !game.isLevelComplete) {
            game.restartLevel(length)
            clockStart = SystemClock.elapsedRealtime()
            save()
        }
        updateHud()
    }

    private fun showLevelComplete(animate: Boolean) {
        if (!game.isLevelComplete || isFinishing) return
        binding.levelCompleteTitle.text = getString(R.string.level_complete_title, game.level)
        binding.levelCompleteStats.text = getString(
            R.string.level_complete_stats, numbers.format(game.levelScore), game.linesInLevel,
        )
        binding.levelCompleteTime.text = getString(R.string.level_complete_time, formatTime(game.levelTimeMs))
        binding.levelCompleteFastest.text =
            if (game.level > 1 && game.fastestLevelMs == game.levelTimeMs) getString(R.string.level_complete_new_fastest)
            else getString(R.string.level_complete_fastest, formatTime(game.fastestLevelMs))
        binding.levelCompleteFastest.visibility = if (game.level > 1) View.VISIBLE else View.GONE
        binding.levelCompleteBest.visibility =
            if (game.level > 1 && game.levelScore > 0 && game.levelScore >= game.bestLevelScore) View.VISIBLE else View.GONE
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
        // A clear change of scene for the new level.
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

    private fun showSettings() {
        val view = DialogSettingsBinding.inflate(layoutInflater)
        view.soundSwitch.isChecked = prefs.soundOn
        view.hapticsSwitch.isChecked = prefs.hapticsOn
        view.soundSwitch.setOnCheckedChangeListener { _, on -> prefs.soundOn = on; sounds.enabled = on }
        view.hapticsSwitch.setOnCheckedChangeListener { _, on -> prefs.hapticsOn = on }
        fun refreshValues() {
            view.soundStyleValue.setText(sounds.set.label)
            view.backgroundValue.text = backgroundLabels()[prefs.backgroundStatic + 1]
        }
        refreshValues()
        view.restartButton.isEnabled = !game.isLevelComplete
        val dialog = MaterialAlertDialogBuilder(this)
            .setTitle(R.string.settings)
            .setView(view.root)
            .setPositiveButton(R.string.close, null)
            .show()
        view.soundStyleRow.setOnClickListener { chooseSoundSet { refreshValues() } }
        view.backgroundRow.setOnClickListener { chooseBackground { refreshValues() } }
        view.howToPlayButton.setOnClickListener { dialog.dismiss(); showHowToPlay() }
        view.restartButton.setOnClickListener { dialog.dismiss(); confirmRestart() }
    }

    private fun chooseSoundSet(onChanged: () -> Unit) {
        val sets = SoundSet.entries
        MaterialAlertDialogBuilder(this)
            .setTitle(R.string.setting_sounds)
            .setSingleChoiceItems(sets.map { getString(it.label) }.toTypedArray(), sounds.set.ordinal) { _, which ->
                // Picking one plays a preview, so it's easy to compare.
                prefs.soundSet = which
                sounds.changeSet(sets[which])
                onChanged()
            }
            .setPositiveButton(R.string.ok, null)
            .show()
    }

    private fun chooseBackground(onChanged: () -> Unit) {
        MaterialAlertDialogBuilder(this)
            .setTitle(R.string.setting_background)
            .setSingleChoiceItems(backgroundLabels(), prefs.backgroundStatic + 1) { _, which ->
                prefs.backgroundStatic = which - 1
                shownPhase = prefs.backgroundPhase
                applyBackground()
                onChanged()
            }
            .setPositiveButton(R.string.ok, null)
            .show()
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
