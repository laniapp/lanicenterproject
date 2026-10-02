# Flutter / Play Core
-keep class io.flutter.** { *; }
-keep class com.lanicenter.supplier.** { *; }

# Flutter Play Store deferred components (unused)
-dontwarn com.google.android.play.core.**

# Keep Gson / JSON reflection surfaces used by plugins
-keepattributes Signature
-keepattributes *Annotation*
-dontwarn javax.annotation.**

# Local notifications
-keep class com.dexterous.** { *; }
