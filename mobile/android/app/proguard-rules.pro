# Preserves ml kit text recognition classes during release minification.
-keep class com.google.mlkit.** { *; }

# Suppress missing class errors for unused non latin ocr script packages.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
