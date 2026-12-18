-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**

-keep class com.dexterous.** { *; }
-keepattributes Signature, *Annotation*
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
