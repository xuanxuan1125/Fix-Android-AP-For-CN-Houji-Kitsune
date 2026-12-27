# Fix Android AP For CN · Houji Kitsune

小米 14 国行 houji 的 **6 GHz Wi-Fi 开关**。V0.3.0 面向 HyperOS `3.0.302.0.WNCCNXM.C06`、Android 16、Kitsune Mask 27001 和 LSPosed 2.0.2。

配套 App 只负责显示和切换 6 GHz 状态。首次安装沿用原厂模式。开启后保存设置，每次开机由 Kitsune 在系统与 LSPosed 就绪后恢复。驱动仍使用本机原厂文件，切换期间 Wi-Fi 会短暂重新初始化。状态以实际法规域与信道列表为准。

[安装和恢复](docs/安装与恢复.md) · [构建 APK](app-work/BUILD.md) · [更新日志](docs/更新日志.md)

开关沿用上游 US 法规域方式，适用于所在地区允许该模式的环境。开启状态与能否扫到附近接入点分别验证。请在 Releases 获取同一版本的 ZIP 和配套 APK。

原作者 Batten1226。GPL-3.0，见 [许可证](LICENSE) 与 [署名](NOTICE.md)。
