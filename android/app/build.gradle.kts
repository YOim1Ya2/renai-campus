import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("org.jetbrains.kotlin.plugin.compose")
}

val releaseKeystorePropertiesFile = rootProject.file("key.properties")
val releaseSigningPropertyNames = listOf("storePassword", "keyPassword", "keyAlias", "storeFile")
val releaseSigningProperties = Properties()
val releaseSigningIssues = mutableListOf<String>()

if (!releaseKeystorePropertiesFile.isFile) {
    releaseSigningIssues += "missing ${releaseKeystorePropertiesFile.path}"
} else {
    FileInputStream(releaseKeystorePropertiesFile).use { releaseSigningProperties.load(it) }
    val missingProperties = releaseSigningPropertyNames.filter {
        releaseSigningProperties.getProperty(it).isNullOrBlank()
    }
    if (missingProperties.isNotEmpty()) {
        releaseSigningIssues += "missing or blank properties: ${missingProperties.joinToString()}"
    } else {
        val keystorePath = releaseSigningProperties.getProperty("storeFile")
        if (!keystorePath.endsWith(".jks", ignoreCase = true)) {
            releaseSigningIssues += "storeFile must point to a .jks file"
        } else if (!file(keystorePath).isFile) {
            releaseSigningIssues += "storeFile does not point to an existing file"
        }
    }
}
val isReleaseSigningReady = releaseSigningIssues.isEmpty()
val allowDebugReleaseSigning =
    findProperty("allowDebugReleaseSigning")?.toString()?.equals("true", ignoreCase = true) == true

val validateReleaseSigning = tasks.register("validateReleaseSigning") {
    group = "verification"
    description = "校验 Release 正式签名配置；缺少 android/key.properties 时默认拒绝回退到 debug 签名。"
    doLast {
        if (!isReleaseSigningReady && !allowDebugReleaseSigning) {
            throw GradleException(
                "Refusing release build: invalid signing configuration (${releaseSigningIssues.joinToString("; ")}). " +
                    "Configure storePassword, keyPassword, keyAlias and storeFile in android/key.properties; " +
                    "storeFile must point to an existing .jks file. " +
                    "Pass -PallowDebugReleaseSigning=true only if you explicitly intend to sign a local release APK with the debug key.",
            )
        }
    }
}

tasks.configureEach {
    if (name != "validateReleaseSigning" && name.contains("Release")) {
        dependsOn(validateReleaseSigning)
    }
}

android {
    namespace = "io.github.yoim1ya2.renaicampus"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        if (isReleaseSigningReady) {
            create("release") {
                keyAlias = releaseSigningProperties.getProperty("keyAlias")
                keyPassword = releaseSigningProperties.getProperty("keyPassword")
                storeFile = file(releaseSigningProperties.getProperty("storeFile"))
                storePassword = releaseSigningProperties.getProperty("storePassword")
            }
        }
    }

    defaultConfig {
        applicationId = "io.github.yoim1ya2.renaicampus"
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildFeatures {
        compose = true
    }

    packaging {
        jniLibs.useLegacyPackaging = true
    }

    buildTypes {
        release {
            signingConfig = when {
                isReleaseSigningReady -> signingConfigs.getByName("release")
                allowDebugReleaseSigning -> signingConfigs.getByName("debug")
                else -> null
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // 原生快递模块（从 SchedR 迁入）使用的 Compose 页面与共享玻璃组件。
    implementation(platform("androidx.compose:compose-bom:2025.12.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-graphics")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended:1.7.8")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.9.1")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.1")
    implementation("androidx.core:core-ktx:1.16.0")
    implementation("androidx.work:work-runtime-ktx:2.11.2")
    implementation("io.github.kyant0:backdrop:1.0.6")
    implementation("io.github.kyant0:shapes:1.2.0")

    // 仅服务快递模块的独立网络、序列化、凭据加密与验证码承载。
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation("com.squareup.okhttp3:logging-interceptor:4.12.0")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.11.0")
    implementation("androidx.security:security-crypto:1.1.0-alpha06")
    implementation("com.google.zxing:core:3.5.3")
    implementation("io.coil-kt:coil-compose:2.6.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("javax.inject:javax.inject:1")
    implementation("androidx.webkit:webkit:1.11.0")

    // 仅用于本地 JVM 单元测试（状态机），不进入 APK 运行时。
    testImplementation("junit:junit:4.13.2")
}
