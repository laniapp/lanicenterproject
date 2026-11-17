# Flutter / Play Core
-keep class io.flutter.** { *; }
-keep class com.lanicenter.supplier.** { *; }

# Flutter Play Store deferred components (unused)
-dontwarn com.google.android.play.core.**
-keep class com.google.android.play.core.appupdate.** { *; }
-keep class com.google.android.play.core.install.** { *; }

# Keep Gson / JSON reflection surfaces used by plugins
-keepattributes Signature
-keepattributes *Annotation*
-dontwarn javax.annotation.**
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# Local notifications
-keep class com.dexterous.** { *; }
