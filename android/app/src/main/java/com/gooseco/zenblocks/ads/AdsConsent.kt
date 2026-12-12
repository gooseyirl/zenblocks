package com.gooseco.zenblocks.ads

import android.app.Activity
import android.content.Context
import com.google.android.gms.ads.MobileAds
import com.google.android.ump.ConsentInformation
import com.google.android.ump.ConsentRequestParameters
import com.google.android.ump.UserMessagingPlatform

/**
 * Asks for ad consent (Google's User Messaging Platform) before any ad is
 * requested, as AdMob requires for users in the EEA, UK and Switzerland.
 *
 * MainActivity calls [gather] on every launch. The interstitial loader calls
 * [whenReady]; the block runs once the Mobile Ads SDK has been started, which
 * only happens when consent allows ads to be requested.
 */
object AdsConsent {

    /** The consent and ads SDK calls, behind an interface so tests can fake them. */
    interface Gateway {
        fun requestConsent(activity: Activity, onDone: () -> Unit)
        fun canRequestAds(context: Context): Boolean
        fun isPrivacyOptionsRequired(context: Context): Boolean
        fun showPrivacyOptions(activity: Activity, onDone: () -> Unit)
        fun startAds(context: Context, onDone: () -> Unit)
    }

    var gateway: Gateway = UmpGateway

    /** Called after a consent update finishes, so Settings can show or hide "Privacy settings". */
    var onConsentUpdated: (() -> Unit)? = null

    private var adsStarting = false
    private var adsStarted = false
    private val waiting = mutableListOf<() -> Unit>()

    /** Updates consent, shows the consent form if one is needed, then starts ads if allowed. */
    fun gather(activity: Activity, onDone: () -> Unit = {}) {
        val appContext = activity.applicationContext
        gateway.requestConsent(activity) {
            startAdsIfAllowed(appContext)
            onConsentUpdated?.invoke()
            onDone()
        }
        // Consent given on an earlier launch still counts while the update runs.
        startAdsIfAllowed(appContext)
    }

    /** Runs [block] once ads may be requested. Never runs it if consent doesn't allow ads. */
    fun whenReady(context: Context, block: () -> Unit) {
        if (adsStarted) {
            block()
            return
        }
        waiting += block
        startAdsIfAllowed(context.applicationContext)
    }

    fun isPrivacyOptionsRequired(context: Context): Boolean =
        gateway.isPrivacyOptionsRequired(context)

    /** Shows the form where users can change their ad consent later. */
    fun showPrivacyOptions(activity: Activity, onDone: () -> Unit = {}) {
        val appContext = activity.applicationContext
        gateway.showPrivacyOptions(activity) {
            startAdsIfAllowed(appContext)
            onDone()
        }
    }

    private fun startAdsIfAllowed(context: Context) {
        if (adsStarted || adsStarting || !gateway.canRequestAds(context)) return
        adsStarting = true
        gateway.startAds(context) {
            adsStarted = true
            adsStarting = false
            val blocks = waiting.toList()
            waiting.clear()
            blocks.forEach { it() }
        }
    }

    /** Forgets all state. For tests only. */
    internal fun resetForTest(gateway: Gateway) {
        this.gateway = gateway
        onConsentUpdated = null
        adsStarting = false
        adsStarted = false
        waiting.clear()
    }

    private object UmpGateway : Gateway {
        private fun info(context: Context): ConsentInformation =
            UserMessagingPlatform.getConsentInformation(context)

        override fun requestConsent(activity: Activity, onDone: () -> Unit) {
            info(activity).requestConsentInfoUpdate(
                activity,
                ConsentRequestParameters.Builder().build(),
                {
                    UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity) { onDone() }
                },
                { onDone() }
            )
        }

        override fun canRequestAds(context: Context) = info(context).canRequestAds()

        override fun isPrivacyOptionsRequired(context: Context) =
            info(context).privacyOptionsRequirementStatus ==
                ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED

        override fun showPrivacyOptions(activity: Activity, onDone: () -> Unit) {
            UserMessagingPlatform.showPrivacyOptionsForm(activity) { onDone() }
        }

        override fun startAds(context: Context, onDone: () -> Unit) {
            MobileAds.initialize(context) { onDone() }
        }
    }
}
