# Flutter / Dio / Secure storage
-keep class io.flutter.** { *; }
-keep class com.lanicenter.app.** { *; }
-dontwarn okhttp3.**
-dontwarn okio.**

# Kyant Backdrop / shapes (AGSL liquid glass)
-keep class com.kyant.backdrop.** { *; }
-keep class com.kyant.shapes.** { *; }
-keepclassmembers class com.kyant.backdrop.** { *; }
-dontwarn com.kyant.**

# Jetpack AppFunctions (KSP-generated service + schema)
-keep class androidx.appfunctions.** { *; }
-keepclassmembers class * {
    @androidx.appfunctions.AppFunction <methods>;
}
-keep class * extends androidx.appfunctions.AppFunctionService { *; }
-dontwarn androidx.appfunctions.**

# Flutter Play Store deferred components (unused)
-dontwarn com.google.android.play.core.**
-keep class com.google.android.play.core.appupdate.** { *; }
-keep class com.google.android.play.core.install.** { *; }
