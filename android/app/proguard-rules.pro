# Wonder Junction — R8 / ProGuard rules for release builds.

# Reflection & Kotlin metadata annotations used by plugins
-keepattributes *Annotation*
-keepattributes Signature
-keepattributes InnerClasses
-keepattributes EnclosingMethod

# Notifications & scheduling plugins
-keep class com.dexterous.** { *; }

# Appwrite & web auth callbacks
-keep class io.appwrite.** { *; }
-dontwarn io.appwrite.**
-keep class com.linusu.flutter_web_auth_2.** { *; }
-dontwarn com.linusu.flutter_web_auth_2.**

# OkHttp / Conscrypt / BouncyCastle TLS optional runtime classes
-dontwarn java.lang.invoke.StringConcatFactory
-dontwarn org.slf4j.**
-dontwarn org.bouncycastle.jsse.**
-dontwarn org.conscrypt.**
-dontwarn okhttp3.**
-dontwarn androidx.**
