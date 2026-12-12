import java.util.Properties

plugins {
    id("com.android.application")
}

// Real AdMob IDs come from local.properties (not in git). The release workflow
// writes them from repository secrets. Without them the build uses Google's
// test IDs, which show "Test Ad" and earn nothing.
val localProperties = Properties().apply {
    val file = rootProject.file("local.properties")
    if (file.exists()) file.reader(Charsets.UTF_8).use { load(it) }
}
val admobAppId: String =
    localProperties.getProperty("admob.app.id", "ca-app-pub-3940256099942544~3347511713")
val admobInterstitialUnitId: String =
    localProperties.getProperty("admob.interstitial.unit.id", "ca-app-pub-3940256099942544/1033173712")

android {
    namespace = "com.gooseco.zenblocks"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.gooseco.zenblocks"
        minSdk = 24
        targetSdk = 36
        versionCode = 1
        versionName = "1.0.0"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

        manifestPlaceholders["admobAppId"] = admobAppId
        resValue("string", "admob_interstitial_unit_id", admobInterstitialUnitId)

        // Off switch for ads, e.g. for screenshots.
        buildConfigField("boolean", "ADS_ENABLED", "true")
    }

    buildTypes {
        release {
            // R8 full mode (the AGP default) with code and resource shrinking.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        viewBinding = true
        buildConfig = true
    }

    testOptions {
        unitTests.isIncludeAndroidResources = true
        unitTests.all {
            it.testLogging {
                exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
            }
        }
    }
}

base {
    archivesName.set("zen-blocks-${android.defaultConfig.versionName}")
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.19.1")
    implementation("androidx.appcompat:appcompat:1.8.0")
    implementation("androidx.activity:activity-ktx:1.13.0")
    implementation("com.google.android.material:material:1.13.0")
    implementation("androidx.constraintlayout:constraintlayout:2.2.2")

    // Google AdMob (interstitial every 5 levels) and ad consent (UMP)
    implementation("com.google.android.gms:play-services-ads:25.4.0")
    implementation("com.google.android.ump:user-messaging-platform:4.0.0")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation("androidx.test:core-ktx:1.7.0")
    testImplementation("androidx.test.ext:junit-ktx:1.3.0")
}
