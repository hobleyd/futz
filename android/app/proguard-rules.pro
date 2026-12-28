# The engine's JNI functions are found by name.
-keep class au.com.sharpblue.futz.core.Native { *; }
# Bouncy Castle has parts for things Android hasn't got, which aren't used.
-dontwarn javax.naming.**
-dontwarn org.bouncycastle.**
