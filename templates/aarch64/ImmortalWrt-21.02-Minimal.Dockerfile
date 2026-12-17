# ImmortalWrt 21.02 minimal rootfs for Droidspaces macvlan Secondary Gateway mode.
#
# MACVLAN Secondary Gateway MODE (IPv6 PROXYING ENABLED):
#   - Container joins the upstream LAN (e.g. 192.168.1.0/24) via a macvlan
#     interface on eth0. It is a peer on the LAN, not a NAT router.
#   - LAN IP is STATIC so clients can reliably point their gateway/DNS at it.
#   - DHCPv4 is DISABLED. The main router keeps handing out IPv4 addresses.
#   - DHCPv6 is DISABLED (no address assignment). RA is ENABLED with
#     ra_default=2 so the Secondary Gateway advertises itself as the IPv6 default
#     gateway. Clients keep the global IPv6 addresses they got from the main
#     router's SLAAC, but their default route points here.
#   - No masquerade, no NAT66, no ULA. IPv6 is forwarded, not translated.
#   - Clients must accept this router's RA (or have their IPv6 gateway set
#     manually to the Secondary Gateway's link-local address) for IPv6 to be proxied.

ARG IMMORTALWRT_VERSION=21.02.7

# Stage 1: include official ARM64 rootfs
FROM scratch AS iwrt
ARG IMMORTALWRT_VERSION
ADD rootfs/immortalwrt/aarch64/${IMMORTALWRT_VERSION}/rootfs.tar.gz /

# Stage 2: customize on scratch (=build arch) so opkg below runs aarch64 binaries under QEMU
FROM scratch AS customizer
COPY --from=iwrt / /

ARG MAIN_GATEWAY
ARG SECONDARY_GATEWAY

RUN <<EOF_RUN
set -e
mkdir -p /var/lock /var/run /tmp
opkg update

# 21.02 uses firewall3 + iptables/ip6tables (userspace binaries & shared libs; host kernel provides modules)
opkg install firewall iptables ip6tables iptables-mod-extra iptables-mod-tproxy iptables-mod-nat-extra ip6tables-mod-nat
opkg install ipset ip-full coreutils-base64 ca-bundle curl procd-ujail wget-ssl
opkg install bash nano vim

# Android AID groups: root needs these or the kernel blocks AF_INET sockets
grep -q '^aid_inet:'      /etc/group || echo 'aid_inet:x:3003:root'      >> /etc/group
grep -q '^aid_net_raw:'   /etc/group || echo 'aid_net_raw:x:3004:root'   >> /etc/group
grep -q '^aid_net_admin:' /etc/group || echo 'aid_net_admin:x:3005:root' >> /etc/group

opkg install shadow shadow-utils
usermod -a -G aid_inet,aid_net_raw,aid_net_admin root || true

# Argon Theme
opkg install luci-theme-argon luci-app-argon-config luci-i18n-argon-config-zh-cn 
uci set luci.main.mediaurlbase='/luci-static/argon'
uci commit luci

# ---------------------------------------------------------------------------
# Network: single macvlan uplink, static IP on the upstream LAN.
# Replace ipaddr/gateway/dns with values matching your LAN if different.
# ---------------------------------------------------------------------------
cat > /etc/config/network <<'NETEOF'
config interface 'loopback'
	option device 'lo'
	option proto 'static'
	option ipaddr '127.0.0.1'
	option netmask '255.0.0.0'

config interface 'lan'
	option device 'eth0'
	option proto 'static'
	option ipaddr '__SECONDARY_GATEWAY__'
	option netmask '255.255.255.0'
	option gateway '__MAIN_GATEWAY__'
	list dns '__MAIN_GATEWAY__'

config interface 'lan6'
	option device 'eth0'
	option proto 'dhcpv6'
	option reqaddress 'try'
	option reqprefix 'no'
	option sourcefilter '0'
NETEOF

sed -i \
  -e "s/__SECONDARY_GATEWAY__/${SECONDARY_GATEWAY}/g" \
  -e "s/__MAIN_GATEWAY__/${MAIN_GATEWAY}/g" \
  /etc/config/network

# Verify substitution actually happened (visible in build logs).
echo "--- /etc/config/network (after substitution) ---"
grep -E "ipaddr|gateway|dns" /etc/config/network
grep -q "__MAIN_GATEWAY__\|__SECONDARY_GATEWAY__" /etc/config/network \
  && { echo "ERROR: placeholder substitution failed" >&2; exit 1; } || true

# ---------------------------------------------------------------------------
# DHCP / RA: DHCPv4 and DHCPv6 disabled; RA enabled to advertise this router
# as the IPv6 default gateway.
# ---------------------------------------------------------------------------
uci batch <<'DHCPEOF'
set dhcp.@dnsmasq[0].dhcp='disabled'
set dhcp.lan.dhcpv6='disabled'
set dhcp.lan.ra='server'
set dhcp.lan.ra_default='2'
set dhcp.lan.ra_preference='high'
set dhcp.lan.ra_slaac='0'
set dhcp.lan.ndp='relay'
set dhcp.lan.ignore='1'
commit dhcp
DHCPEOF

cat > /etc/hotplug.d/net/30-droidspaces-claim <<'CLAIMEOF'
[ "$ACTION" = add ] || exit 0
for i in $(ubus call network.interface dump | jsonfilter -e "@.interface[@.device='$INTERFACE' && @.up=false && @.autostart=true].interface"); do
	logger -t droidspaces "retrying the claim of $INTERFACE for $i"
	ubus call network.interface."$i" up
done
CLAIMEOF

# ---------------------------------------------------------------------------
# Firewall: Secondary Gateway with firewall3/iptables.
# Single LAN zone, no NAT, no zone isolation. Forward is ACCEPT so IPv4/IPv6
# traffic from clients reaches this router and is forwarded onward.
# ---------------------------------------------------------------------------
cat > /etc/config/firewall <<'FWEOF'
config defaults
	option syn_flood '0'
	option input 'ACCEPT'
	option output 'ACCEPT'
	option forward 'ACCEPT'

config zone
	option name 'lan'
	option input 'ACCEPT'
	option output 'ACCEPT'
	option forward 'ACCEPT'
	option masq '1'
	option mtu_fix '1'
	list network 'lan'
	list network 'lan6'

config rule
	option name 'Allow-ICMPv6'
	option src 'lan'
	option proto 'icmp'
	option family 'ipv6'
	list icmp_type 'echo-request'
	list icmp_type 'echo-reply'
	list icmp_type 'destination-unreachable'
	list icmp_type 'packet-too-big'
	list icmp_type 'time-exceeded'
	list icmp_type 'bad-header'
	list icmp_type 'unknown-header-type'
	list icmp_type 'router-solicitation'
	list icmp_type 'neighbour-solicitation'
	list icmp_type 'router-advertisement'
	list icmp_type 'neighbour-advertisement'
	option target 'ACCEPT'
FWEOF

echo 'net.ipv4.ip_forward=1' > /etc/sysctl.d/30-ipv4-forward.conf
echo 'net.ipv6.conf.all.forwarding=1' > /etc/sysctl.d/31-ipv6-forward.conf

# debugfs has one superblock for the whole machine. Mounting it here without a
# mode option resets the host's /sys/kernel/debug to 0700, and Android's
# webview_zygote then dies on its next fork: Chrome and WebView stay broken
# until the phone reboots. Nothing in this image needs debugfs.
sed -i '/-t debugfs debugfs/d' /etc/init.d/boot
if grep -q debugfs /etc/init.d/boot; then echo "debugfs mount still in /etc/init.d/boot"; exit 1; fi

# procd's ujail builds each jail's /dev with mknod, which an unprivileged
# Droidspaces container (a user namespace) refuses, so every jailed service
# (dnsmasq, odhcpd...) crash-loops and the LAN gets no DHCP or DNS. procd runs
# a service unjailed when /sbin/ujail is missing, so this sets it aside at boot
# when mknod is refused and puts it back when it works: a privileged container,
# or one converted back, keeps its jails.
cat > /etc/init.d/droidspaces-ujail <<'UJAILEOF'
#!/bin/sh /etc/rc.common
# Droidspaces: ujail builds each jail's /dev with mknod, which an unprivileged
# container (a user namespace) refuses, and procd runs services unjailed when
# /sbin/ujail is missing. Without it those services also lose procd's seccomp
# profiles; the container's own namespace and seccomp still hold them.
START=11

boot() {
	if mknod /tmp/.ds-ujail-probe c 1 3 2>/dev/null; then
		rm -f /tmp/.ds-ujail-probe
		[ -e /sbin/ujail.droidspaces-off ] && mv /sbin/ujail.droidspaces-off /sbin/ujail
	else
		[ -e /sbin/ujail ] && mv /sbin/ujail /sbin/ujail.droidspaces-off
	fi
	return 0
}
UJAILEOF
chmod 755 /etc/init.d/droidspaces-ujail
mkdir -p /etc/rc.d
ln -sf ../init.d/droidspaces-ujail /etc/rc.d/S11droidspaces-ujail
echo "ImmortalWrt 21.02 macvlan Secondary Gateway (iptables/fw3, IPv6 proxy) built on $(date)" > /etc/droidspaces

# Trim opkg lists; keep /tmp (resolv.conf symlink + tmpfs at runtime)
rm -rf /var/opkg-lists/* 2>/dev/null || true
EOF_RUN

# Stage 3: flatten to scratch for export
FROM scratch AS export
LABEL droidspaces.name="ImmortalWrt 21.02 - Macvlan Secondary Gateway (iptables+firewall3)" \
      droidspaces.distro="ImmortalWrt" \
      droidspaces.description="Minimal ImmortalWrt 21.02 Secondary Gateway for Droidspaces macvlan mode, with IPv6 proxying. Joins the upstream LAN as a peer (static IP). DHCPv4/DHCPv6 disabled; RA enabled with ra_default=2 so the Secondary Gateway advertises itself as the IPv6 default gateway while clients keep their main-router SLAAC addresses. IPv6 is forwarded, not NAT'd. FW3 + iptables. No debugfs mount." \
      droidspaces.author="Droidspaces developers"
COPY --from=customizer / /
