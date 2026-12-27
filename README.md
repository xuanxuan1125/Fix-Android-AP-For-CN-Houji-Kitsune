# Fix Android AP For CN · Houji Kitsune

小米 14 国行 houji 的 **6 GHz Wi-Fi 开关**。V0.3.0 面向 HyperOS `3.0.302.0.WNCCNXM.C06`、Android 16、Kitsune Mask 27001 和 LSPosed 2.0.2。

配套 App 只负责显示和切换 6 GHz 状态。首次安装沿用原厂模式。开启后保存设置，每次开机由 Kitsune 在系统与 LSPosed 就绪后恢复。驱动仍使用本机原厂文件，切换期间 Wi-Fi 会短暂重新初始化。状态以实际法规域与信道列表为准。

[安装和恢复](docs/安装与恢复.md) · [构建 APK](app-work/BUILD.md) · [更新日志](docs/更新日志.md)

## V0.3.0 真机验收

实测环境为小米 14 国行 houji（23127PN0CC）、HyperOS `3.0.302.0.WNCCNXM.C06`、Android 16、Kitsune Mask 27001 和 LSPosed 2.0.2。

1. 安装 V0.3.0 模块和 APK，在 LSPosed 仅启用「系统框架」作用域。第一次重启后，在 App 打开 6 GHz。
2. **第二次重启后无需打开 App，6 GHz 自动恢复。** 开机服务记录为 `STATE=active`，验收时未运行 App 进程。WLAN 驱动和 Android 框架均报告 `US`，设备报告 58 个 6 GHz 客户端信道。
3. **被动扫描实测发现 1 个 6 GHz 接入点，频率为 6135 MHz。** Android 扫描列表也显示了该接入点。原厂驱动和配置文件校验通过。本次未开启或测试热点。

开关沿用上游 US 法规域方式，适用于所在地区允许该模式的环境。开启状态与能否扫到附近接入点分别验证。请在 Releases 获取同一版本的 ZIP 和配套 APK。

原作者 Batten1226。GPL-3.0，见 [许可证](LICENSE) 与 [署名](NOTICE.md)。
