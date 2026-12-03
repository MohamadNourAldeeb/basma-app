# Flutter / plugins keep rules are provided by the Flutter Gradle plugin.
# Strip verbose logging from release builds.
-assumenosideeffects class android.util.Log {
    public static int v(...);
    public static int d(...);
    public static int i(...);
}
-dontwarn com.google.android.play.core.**
