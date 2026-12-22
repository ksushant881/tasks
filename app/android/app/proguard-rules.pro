-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**

-keep class com.dexterous.** { *; }
-keepattributes Signature, *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken

# Glance ActionCallback classes are instantiated by class name via reflection.
-keep class * implements androidx.glance.appwidget.action.ActionCallback {
    <init>(...);
}
-keep class dev.selfhostit.tasks.widget.** { *; }

# home_widget background broadcast + Flutter callback dispatcher.
-keep class es.antonborri.home_widget.** { *; }
-keep class io.flutter.view.FlutterCallbackInformation { *; }
