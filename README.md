<div align="center">

<img src="assets/images/icon.png" alt="Monex Flow" width="88">

# Monex Flow

Monex Flow 是一款基于 FlClash 二次开发的开源 Android 代理客户端，致力于提供简洁、美观、流畅的网络代理体验。

采用仿 iOS 风格的圆润界面设计，针对 Android 17 与 ColorOS 17 进行适配优化，支持智能连接、自定义流体云、实时流量显示、系统快捷开关等功能。

在保留原版核心功能的基础上，进一步优化界面设计、交互动效与日常使用体验。

开发者：MoQiu

感谢 FlClash 及相关开源项目开发者的贡献。

</div>

## 功能

- **mihomo (Clash.Meta) 内核**：规则分流、代理组、延迟测试、系统代理与 TUN 模式
- **配置管理**：订阅链接或文件导入，内置编辑器、覆写脚本、自定义规则、代理与代理组
- **实时查看**：连接、请求、DNS 查询与日志
- **仿 iOS 风格圆润界面**：针对 Android 17 与 ColorOS 17 适配优化
- **智能连接、自定义流体云、实时流量显示、系统快捷开关**
- **备份与恢复**：支持 WebDAV 或本地文件

## 下载

在 [Releases](../../releases) 页面下载最新版 APK（arm64）。

## 从源码构建

需要 Flutter 3.50+：

```bash
flutter pub get
flutter build apk --release
```

## 致谢

- [FlClash](https://github.com/chen08209/FlClash)
- [mihomo / Clash.Meta](https://github.com/MetaCubeX/mihomo)

## 开源协议

GPL-3.0，详见 [LICENSE](LICENSE)。
