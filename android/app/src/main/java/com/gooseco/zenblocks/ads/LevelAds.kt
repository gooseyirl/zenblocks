package com.gooseco.zenblocks.ads

import android.app.Activity
import com.gooseco.zenblocks.BuildConfig
import com.gooseco.zenblocks.R
import com.google.android.gms.ads.AdError
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.FullScreenContentCallback
import com.google.android.gms.ads.LoadAdError
import com.google.android.gms.ads.interstitial.InterstitialAd
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback

/**
 * The full-screen ad shown between levels, only after every fifth level
 * (see [com.gooseco.zenblocks.game.AdPacing]). It is loaded ahead of time so
 * it's ready when due. If it isn't ready, the game simply carries on.
 */
class LevelAds(private val activity: Activity) {
    private var ad: InterstitialAd? = null
    private var loading = false
    private var released = false

    /** Starts loading once ad consent allows it. */
    fun preload() {
        if (!BuildConfig.ADS_ENABLED) return
        AdsConsent.whenReady(activity) { load() }
    }

    private fun load() {
        if (released || ad != null || loading) return
        loading = true
        InterstitialAd.load(
            activity,
            activity.getString(R.string.admob_interstitial_unit_id),
            AdRequest.Builder().build(),
            object : InterstitialAdLoadCallback() {
                override fun onAdLoaded(loaded: InterstitialAd) {
                    loading = false
                    ad = loaded
                }

                override fun onAdFailedToLoad(error: LoadAdError) {
                    loading = false
                }
            },
        )
    }

    /** Shows the ad if one is ready, then runs [onDone]. Runs [onDone] straight away otherwise. */
    fun show(onDone: () -> Unit) {
        val current = ad
        if (current == null) {
            onDone()
            preload()
            return
        }
        ad = null
        current.fullScreenContentCallback = object : FullScreenContentCallback() {
            override fun onAdDismissedFullScreenContent() {
                onDone()
                load()
            }

            override fun onAdFailedToShowFullScreenContent(error: AdError) {
                onDone()
                load()
            }
        }
        current.show(activity)
    }

    fun release() {
        released = true
        ad = null
    }
}
