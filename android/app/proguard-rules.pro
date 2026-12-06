# Keep Google ML Kit text recognition classes (optional script variants are
# referenced by the plugin but only latin is used by VisitPeople CRM).
-keep class com.google.mlkit.vision.text.** { *; }
-dontwarn com.google.mlkit.vision.text.**
-dontwarn com.google.mlkit.**
-keep class com.google.mlkit.** { *; }
-dontwarn org.tensorflow.**
-dontwarn kotlin.**
