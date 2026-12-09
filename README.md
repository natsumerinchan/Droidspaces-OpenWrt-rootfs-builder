# Droidspaces OpenWRT RootFS Builder

本项目的rootfs可用于在Android系统利用DroidSpaces的macvlan网络部署局域网旁路网关

## 基本信息

- 用户名: `root`
- 初始密码: `root`
- 默认容器ip(面板入口): `192.168.1.10`
- 默认主路由网关: `192.168.1.1`

后两者可在workflows手动构建时自行修改，或在安装容器后修改/etc/config/network并重启容器

## 运行要求

- 设备已解BL锁+已Root
- 安装[DroidSpaces](https://github.com/ravindu644/Droidspaces-OSS/releases)
- 内核开启DroidSpaces要求项以及nftables相关配置
- USB有线网卡(WIFI不支持macvlan)+有供电口的OTG转接头
- 有足够的耐心进行调试
