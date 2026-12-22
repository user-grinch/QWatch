# R8 / ProGuard hardening for QWatch Android release builds
-repackageclasses 'o'
-allowaccessmodification
-optimizationpasses 3

# Keep Flutter engine & plugin entry points
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.navideck.universal_ble.** { *; }

# Strip debug logging in release builds
-assumenosideeffects class android.util.Log {
    public static int d(...);
    public static int v(...);
    public static int i(...);
}

# Flutter Play Store deferred components (unused in standalone APK)
-dontwarn com.google.android.play.core.**
