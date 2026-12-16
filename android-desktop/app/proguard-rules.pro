-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-keep class com.throttlekillz.opentune.pc.** { *; }
-dontwarn okhttp3.**
-dontwarn okio.**
