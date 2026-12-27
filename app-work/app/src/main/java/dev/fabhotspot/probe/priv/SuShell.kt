package dev.fabhotspot.probe.priv

import java.io.IOException
import java.util.concurrent.TimeUnit

enum class RadioState { STOCK, ACTIVE, PENDING, ERROR }

data class ModeStatus(val enabled: Boolean, val state: RadioState, val detail: String?)

data class ModeReply(val status: ModeStatus?, val error: String? = null)

fun parseModeStatus(output: String): ModeStatus? {
    val fields = output.lineSequence().mapNotNull { row ->
        val separator = row.indexOf('=')
        if (separator < 1) null else row.substring(0, separator) to row.substring(separator + 1).trim()
    }.groupBy({ it.first }, { it.second })
    val enabled = when (fields["PREFERENCE"]?.singleOrNull()) {
        "on" -> true
        "off" -> false
        else -> return null
    }
    val state = when (fields["STATE"]?.singleOrNull()) {
        "stock" -> RadioState.STOCK
        "active" -> RadioState.ACTIVE
        "pending" -> RadioState.PENDING
        "error" -> RadioState.ERROR
        else -> return null
    }
    return ModeStatus(enabled, state, fields["DETAIL"]?.singleOrNull()?.take(250))
}

object SuShell {
    private const val CONTROL = "/data/adb/modules/fabhotspot_houji_v030/six-mode.sh"
    private const val OUTPUT_LIMIT = 4096

    fun status(): ModeReply = run("status")

    fun setEnabled(enabled: Boolean): ModeReply {
        val reply = run(if (enabled) "enable" else "disable")
        if (reply.status != null) return reply
        return status().copy(error = reply.error ?: "切换结果不明，请确认模块状态。")
    }

    private fun run(action: String): ModeReply {
        val command = "if [ -f $CONTROL ]; then exec /system/bin/sh $CONTROL $action; else exit 127; fi"
        val process = try {
            ProcessBuilder("su", "-c", command).redirectErrorStream(true).start()
        } catch (_: IOException) {
            return ModeReply(null, "无法启动 su，请检查狐狸面具。")
        }
        val output = StringBuffer()
        val reader = Thread {
            try {
                process.inputStream.bufferedReader(Charsets.UTF_8).use { stream ->
                    val chunk = CharArray(1024)
                    while (true) {
                        val size = stream.read(chunk)
                        if (size < 0) break
                        val copy = minOf(size, OUTPUT_LIMIT - output.length)
                        if (copy > 0) output.append(chunk, 0, copy)
                    }
                }
            } catch (_: IOException) {
                // The pipe closes when the child process exits.
            }
        }.apply { isDaemon = true; start() }

        try {
            process.outputStream.close()
            if (!process.waitFor(120, TimeUnit.SECONDS)) {
                process.destroyForcibly()
                return ModeReply(null, "命令等待超时，请重新读取状态。")
            }
            reader.join(1000)
            val code = process.exitValue()
            val mode = parseModeStatus(output.toString())
            val error = when {
                code == 127 && mode == null -> "未找到「小米14 6 GHz Wi-Fi」模块，请检查 Kitsune 安装及重启状态。"
                mode != null && mode.state == RadioState.ERROR -> null
                code != 0 -> "模块命令失败（退出码 $code），请检查 Root 授权及模块状态。"
                mode == null -> "未收到有效的模块状态，请重新读取。"
                else -> null
            }
            return ModeReply(mode, error)
        } catch (_: IOException) {
            process.destroyForcibly()
            return ModeReply(null, "无法读取模块状态，请重新尝试。")
        } catch (_: InterruptedException) {
            process.destroyForcibly()
            Thread.currentThread().interrupt()
            return ModeReply(null, "读取过程被中断。")
        }
    }
}
