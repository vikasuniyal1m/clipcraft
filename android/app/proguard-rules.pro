# Most plugins ship their own consumer-rules.pro (merged automatically by
# AGP), but a few reflection-heavy ones need explicit keeps since R8's
# default optimize config is more aggressive than the plain Flutter one.

# Firebase / Play Services — models are deserialized by field name via
# reflection; stripping/renaming fields breaks that silently at runtime.
-keep class com.google.firebase.** { *; }
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**

# Sentry — stack-trace/breadcrumb classes are inspected by name.
-keep class io.sentry.** { *; }
-dontwarn io.sentry.**

# ffmpeg-kit — JNI calls into native code by class/method name.
-keep class com.antonkarpenko.ffmpegkit.** { *; }
-dontwarn com.antonkarpenko.ffmpegkit.**

# Flutter plugin generated registrant / embedding classes.
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.** { *; }

# Flutter's deferred-components support references Play Core's split-install
# API even though this app doesn't ship any deferred components — the
# classes genuinely aren't on the classpath, so just silence R8 about them.
-dontwarn com.google.android.play.core.splitcompat.**
-dontwarn com.google.android.play.core.splitinstall.**
-dontwarn com.google.android.play.core.tasks.**

# google_mlkit_text_recognition references optional language packs that are
# not on the classpath unless separately depended on — silence R8.
-dontwarn com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions
-dontwarn com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions$Builder
-dontwarn com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions

# Keep anything annotated with @Keep (several AndroidX/plugin classes rely
# on this rather than their own consumer rules).
-keep @androidx.annotation.Keep class * { *; }
-keepclasseswithmembers class * {
    @androidx.annotation.Keep <methods>;
}
