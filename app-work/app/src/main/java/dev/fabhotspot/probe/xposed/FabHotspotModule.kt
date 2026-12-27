package dev.fabhotspot.probe.xposed

import android.os.Build
import android.util.Log
import de.robv.android.xposed.IXposedHookLoadPackage
import de.robv.android.xposed.XC_MethodHook
import de.robv.android.xposed.XposedBridge
import de.robv.android.xposed.callbacks.XC_LoadPackage

private const val TAG = "FabHotspotHoujiSix"
private const val GATE = "debug.fabhotspot.houji.six"
private const val WIFI = "com.android.server.wifi."
private const val SERVICE_MANAGER = "com.android.server.SystemServiceManager"

class FabHotspotModule : IXposedHookLoadPackage {
    private var attached = false

    override fun handleLoadPackage(lpparam: XC_LoadPackage.LoadPackageParam) {
        if (lpparam.packageName !in setOf("android", "system") ||
            lpparam.processName !in setOf("android", "system", "system_server") ||
            Build.VERSION.SDK_INT != 36 || Build.DEVICE != "houji" ||
            Build.MODEL != "23127PN0CC" || Build.VERSION.INCREMENTAL != "OS3.0.302.0.WNCCNXM"
        ) return

        runCatching {
            val manager = Class.forName(SERVICE_MANAGER, false, lpparam.classLoader)
            XposedBridge.hookMethod(manager.getDeclaredMethod("startService", Class::class.java),
                object : XC_MethodHook() {
                    override fun beforeHookedMethod(param: MethodHookParam) {
                        val service = param.args.firstOrNull() as? Class<*> ?: return
                        if (service.name.startsWith(WIFI)) attach(service.classLoader)
                    }
                })
            runCatching {
                val fromJar = manager.getDeclaredMethod(
                    "startServiceFromJar", String::class.java, String::class.java
                )
                XposedBridge.hookMethod(fromJar, object : XC_MethodHook() {
                    override fun afterHookedMethod(param: MethodHookParam) {
                        val service = param.result ?: return
                        if (service.javaClass.name.startsWith(WIFI)) attach(service.javaClass.classLoader)
                    }
                })
            }
        }.onFailure { Log.w(TAG, "Wi-Fi class loader hook unavailable") }
    }

    @Synchronized
    private fun attach(loader: ClassLoader?) {
        if (attached) return
        runCatching {
            val properties = Class.forName("android.os.SystemProperties")
            val getProperty = properties.getDeclaredMethod("get", String::class.java)
            val country = Class.forName(WIFI + "WifiCountryCode", false, loader)
            val pick = country.getDeclaredMethod("pickCountryCode", Boolean::class.javaPrimitiveType)
            XposedBridge.hookMethod(pick, object : XC_MethodHook() {
                override fun beforeHookedMethod(param: MethodHookParam) {
                    if (runCatching { getProperty.invoke(null, GATE) == "active" }.getOrDefault(false)) {
                        param.result = "US"
                    }
                }
            })
            attached = true
            Log.i(TAG, "6 GHz country hook attached")
        }.onFailure { Log.w(TAG, "6 GHz country hook unavailable") }
    }
}
