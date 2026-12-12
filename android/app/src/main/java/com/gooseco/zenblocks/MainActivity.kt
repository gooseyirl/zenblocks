package com.gooseco.zenblocks

import android.os.Build
import android.os.Bundle
import android.view.HapticFeedbackConstants
import android.view.View
import android.view.ViewGroup
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.updatePadding
import com.gooseco.zenblocks.ads.AdsConsent
import com.gooseco.zenblocks.ads.LevelAds
import com.gooseco.zenblocks.audio.SoundFx
import com.gooseco.zenblocks.databinding.ActivityMainBinding
import com.gooseco.zenblocks.databinding.DialogSettingsBinding
import com.gooseco.zenblocks.game.AdPacing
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
    private lateinit var ads: LevelAds
    private lateinit var game: GameState
    private val numbers: NumberFormat = NumberFormat.getIntegerInstance()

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
        sounds = SoundFx(this).also { it.enabled = prefs.soundOn }
        ads = LevelAds(this)

        game = GameSave.decode(prefs.savedGame) ?: GameState.newGame()
        binding.gameView.listener = this
        binding.gameView.game = game

        binding.settingsButton.setOnClickListener { showSettings() }
        binding.nextLevelButton.setOnClickListener { nextLevel() }

        updateHud()
        if (game.isLevelComplete) showLevelComplete(animate = false)

        AdsConsent.gather(this)
        ads.preload()
    }

    override fun onPause() {
        super.onPause()
        save()
    }

    override fun onDestroy() {
        super.onDestroy()
        sounds.release()
        ads.release()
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

    override fun onMove(result: MoveResult) {
        sounds.place()
        haptic(HapticFeedbackConstants.KEYBOARD_TAP)
        val lines = result.placement.lines
        if (lines > 0) {
            sounds.clear(lines, result.combo)
            binding.gameView.postDelayed({
                haptic(if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.CONTEXT_CLICK)
            }, 100)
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

    // ---------------------------------------------------------------- HUD and levels

    private fun updateHud() {
        binding.levelText.text = getString(R.string.level_title, game.level)
        binding.scoreText.text = numbers.format(game.levelScore)
        binding.bestText.text = numbers.format(maxOf(game.bestLevelScore, game.levelScore))
        binding.levelProgress.setProgressCompat(game.placedInLevel, true)
        binding.progressText.text = getString(R.string.pieces_progress, game.placedInLevel, GameState.PIECES_PER_LEVEL)
    }

    private fun showLevelComplete(animate: Boolean) {
        if (!game.isLevelComplete || isFinishing) return
        binding.levelCompleteTitle.text = getString(R.string.level_complete_title, game.level)
        binding.levelCompleteStats.text = getString(
            R.string.level_complete_stats, numbers.format(game.levelScore), game.linesInLevel,
        )
        binding.levelCompleteBest.visibility =
            if (game.levelScore > 0 && game.levelScore >= game.bestLevelScore) View.VISIBLE else View.GONE
        sizeCard()
        val overlay = binding.levelOverlay
        overlay.visibility = View.VISIBLE
        if (animate) {
            overlay.alpha = 0f
            overlay.animate().alpha(1f).setDuration(300).start()
            binding.levelCard.scaleX = 0.85f
            binding.levelCard.scaleY = 0.85f
            binding.levelCard.animate().scaleX(1f).scaleY(1f)
                .setInterpolator(android.view.animation.OvershootInterpolator(1.6f)).setDuration(420).start()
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
        binding.nextLevelButton.isEnabled = false
        val completed = game.level
        val go = {
            game.startNextLevel()
            save()
            binding.levelOverlay.animate().alpha(0f).setDuration(220).withEndAction {
                binding.levelOverlay.visibility = View.GONE
                binding.levelOverlay.alpha = 1f
                binding.nextLevelButton.isEnabled = true
            }.start()
            binding.gameView.onNewLevel()
            updateHud()
        }
        if (AdPacing.isAdDueAfter(completed)) ads.show(go) else go()
    }

    // ---------------------------------------------------------------- settings

    private fun showSettings() {
        val view = DialogSettingsBinding.inflate(layoutInflater)
        view.soundSwitch.isChecked = prefs.soundOn
        view.hapticsSwitch.isChecked = prefs.hapticsOn
        view.soundSwitch.setOnCheckedChangeListener { _, on -> prefs.soundOn = on; sounds.enabled = on }
        view.hapticsSwitch.setOnCheckedChangeListener { _, on -> prefs.hapticsOn = on }
        view.privacyButton.visibility =
            if (AdsConsent.isPrivacyOptionsRequired(this)) View.VISIBLE else View.GONE
        view.restartButton.isEnabled = !game.isLevelComplete
        val dialog = MaterialAlertDialogBuilder(this)
            .setTitle(R.string.settings)
            .setView(view.root)
            .setPositiveButton(R.string.close, null)
            .show()
        view.howToPlayButton.setOnClickListener { dialog.dismiss(); showHowToPlay() }
        view.restartButton.setOnClickListener { dialog.dismiss(); confirmRestart() }
        view.privacyButton.setOnClickListener { dialog.dismiss(); AdsConsent.showPrivacyOptions(this) }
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
                game.restartLevel()
                save()
                binding.gameView.onNewLevel()
                updateHud()
            }
            .show()
    }
}
