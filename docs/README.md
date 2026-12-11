# Droidspaces OpenWRT RootFS Builder

本项目的rootfs可用于在Android系统利用DroidSpaces的macvlan网络部署局域网旁路网关

支持OpenWrt和ImmortalWrt

![](./panel.PNG)

## 基本信息

- 用户名: `root`
- 初始密码: `root`
- 默认容器ip(面板入口): `192.168.1.10`
- 默认主路由网关: `192.168.1.1`

后两者可在workflows手动构建时自行修改，或在安装容器后修改/etc/config/network并重启容器

## 运行要求

- 设备已解BL锁+已Root
- 安装[DroidSpaces](https://github.com/ravindu644/Droidspaces-OSS/releases)
- 内核开启DroidSpaces要求项以及nftables相关配置(22.03起openwrt默认使用firewall4+nftables，最后一个使用默认使用firewall3+iptables的openwrt版本为21.02)
- USB有线网卡(WIFI不支持macvlan)+有供电口的OTG转接头
- 有足够的耐心进行调试

## 容器配置

- 网络模式设置为`Macvlan`-`桥接(默认)`，网络接口绑定在有线网卡(名称通常是eth0)
- 开机自启动

## 可参考的内容
[一加9RT（MT2111_IND）Droidspaces部署ImmortalWrt HomeProxy 与 TPROXY 排障记录](https://gist.github.com/natsumerinchan/4042d5e0396b378c14b1d5d7444bbf0a)

## 镜像来源

- [openwrt/rootfs](https://hub.docker.com/r/openwrt/rootfs/tags)
- ~~[immortalwrt/rootfs](https://hub.docker.com/r/immortalwrt/rootfs/tags)~~ (ImmortalWrt在Docker Hub的镜像架构标注有误无法拉取，改为使用本地rootfs)
- [openwrt.org](https://downloads.openwrt.org/releases/)
- [immortalwrt.org](https://downloads.immortalwrt.org/releases/)

## Credits

- [ravindu644/Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS.git)
- [Droidspaces/Droidspaces-rootfs-builder](https://github.com/Droidspaces/Droidspaces-rootfs-builder.git)
- [openwrt](https://github.com/openwrt/openwrt.git)
- [immortalwrt](https://github.com/immortalwrt/immortalwrt.git)
