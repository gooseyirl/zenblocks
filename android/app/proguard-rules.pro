# R8 rules for release builds (R8 full mode, code + resource shrinking).
# AndroidX, Material, Google Mobile Ads and UMP ship their own consumer rules.
# The app itself uses no reflection: the saved game is a hand-written string
# format (GameSave.kt), so no model classes need keeping.

# Keep line numbers so Play Console crash reports can be de-obfuscated with the
# uploaded mapping.txt.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
