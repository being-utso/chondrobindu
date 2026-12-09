# AndroidX WorkManager & Room Database
-keep class androidx.work.** { *; }
-keep class androidx.room.** { *; }
-keep class androidx.startup.** { *; }
-keep class androidx.sqlite.db.** { *; }
-keep class androidx.arch.core.** { *; }
-dontwarn androidx.work.**
-dontwarn androidx.room.**

# Google ML Kit Text Recognition (unbundled optional scripts)
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
