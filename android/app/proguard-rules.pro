# R8 keep rules for what is instantiated reflectively and not covered by the libraries' own
# consumer rules; R8 would strip or rename those classes.

# WorkManager builds workers by class name from the enqueued WorkRequest.
-keep class * extends androidx.work.ListenableWorker { public <init>(...); }

# App widget entry points, resolved by name from the manifest and the widget provider XML.
-keep class com.CrashOverride.OVMS.** { *; }

# Kotlin coroutines' debug agent probes for these; absent in release.
-dontwarn kotlinx.coroutines.debug.**

# maplibre_android resolves embedder classes over JNI by string name:
# `JClass.forName('io/flutter/plugin/platform/PlatformView')` and the descriptor
# `createPlatformView(I)Lio/flutter/plugin/platform/PlatformView;`. If R8 renames PlatformView,
# the JNI proxy returns null and PlatformViewsController NPEs on `platformView.getView()` when
# the map is created. Its consumer-rules.pro lacks these keeps since 0.3.6.
-keep class io.flutter.plugin.platform.** { *; }
-keep class io.flutter.plugin.common.** { *; }
-keep class io.flutter.embedding.engine.plugins.activity.** { *; }
