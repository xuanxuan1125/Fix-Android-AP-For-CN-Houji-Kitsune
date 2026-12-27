package dev.fabhotspot.probe.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.Card
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import dev.fabhotspot.probe.R
import dev.fabhotspot.probe.priv.ModeReply
import dev.fabhotspot.probe.priv.RadioState
import dev.fabhotspot.probe.priv.SuShell
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
fun ProbeScreen() {
    val scope = rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var reply by remember { mutableStateOf(ModeReply(null)) }

    fun submit(work: () -> ModeReply) {
        if (busy) return
        busy = true
        scope.launch {
            try {
                reply = withContext(Dispatchers.IO) { work() }
            } finally {
                busy = false
            }
        }
    }

    LaunchedEffect(Unit) { submit(SuShell::status) }
    val mode = reply.status
    Surface(Modifier.fillMaxSize()) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.safeDrawing)
                .padding(horizontal = 20.dp, vertical = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text(stringResource(R.string.app_name), style = MaterialTheme.typography.headlineMedium)
            Card(Modifier.fillMaxWidth()) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(20.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("6 GHz Wi-Fi", style = MaterialTheme.typography.titleLarge)
                        Text(
                            when (mode?.state) {
                                RadioState.STOCK -> "当前为原厂模式"
                                RadioState.ACTIVE -> "6 GHz 模式已激活"
                                RadioState.PENDING -> "等待模块应用设置"
                                RadioState.ERROR -> "切换失败"
                                null -> if (busy) "正在读取模块" else "模块状态未知"
                            },
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                    Switch(
                        checked = mode?.enabled == true,
                        enabled = !busy && mode != null,
                        onCheckedChange = { next -> submit { SuShell.setEnabled(next) } },
                    )
                }
            }
            if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
            if (!busy) {
                mode?.detail?.takeIf { it.isNotBlank() }?.let { Text(it) }
                reply.error?.let { Text(it, color = MaterialTheme.colorScheme.error) }
                if (mode == null || mode.state == RadioState.PENDING || mode.state == RadioState.ERROR) {
                    TextButton(onClick = { submit(SuShell::status) }) { Text("刷新状态") }
                }
                if (mode != null && (mode.state == RadioState.PENDING || mode.state == RadioState.ERROR)) {
                    TextButton(onClick = { submit { SuShell.setEnabled(mode.enabled) } }) {
                        Text(if (mode.enabled) "重试开启" else "重试关闭")
                    }
                }
            }
        }
    }
}
