# V0.3.0 APK build

The APK is a station Wi-Fi control for Xiaomi 14 houji. It uses one switch to set the backend's persisted preference and displays the reported hardware state separately. The launcher invokes `/data/adb/modules/fabhotspot_houji_v030/six-mode.sh status|enable|disable` through Kitsune `su`. The module owns all Wi-Fi driver operations. The APK provides no SoftAP controls.

The LSPosed legacy entry `dev.fabhotspot.probe.xposed.FabHotspotModule` is scoped to System Framework. Its framework hook applies `US` only while the module reports `debug.fabhotspot.houji.six=active`. The readiness marker is `FabHotspotHoujiSix: 6 GHz country hook attached`.

## Toolchain

Gradle 8.13, AGP 8.13.2, Kotlin 2.2.21, JDK 17–21, Android SDK Platform 36 and Build Tools 36.0.0. Set `ANDROID_HOME` to the SDK. Supply the legacy Xposed API 82 compile-only JAR.

- Coordinates `de.robv.android.xposed:api:82`.
- [Maven mirror](https://maven.aliyun.com/repository/public/de/robv/android/xposed/api/82/api-82.jar)
- SHA-256 `f48c635f1c7469fdec0e00ad2ea0b7a6b2f5b55065784a35b7ca3a84615e8e25`.

Build from `app-work` with cached dependencies.

```powershell
gradle --offline -PxposedApiJar=C:/path/to/xposed-api-82.jar :app:testReleaseUnitTest :app:assembleRelease
```

Sign `app/build/outputs/apk/release/app-release-unsigned.apk` with Android SDK Build Tools `apksigner`. The delivered APK is signed using the retained project development key. The source distribution contains no private signing key.

Package `dev.fabhotspot.houji.six`, version `0.3.0` (300), minimum and target SDK 36.
