#!/bin/sh
set -eu

# Enable tun module: /dev/net/tun for Tailscale
modprobe tun
grep -qxF "tun" /etc/modules || echo "tun" >> /etc/modules

# Persist IP forwarding for Tailscale subnet routing / optional exit node
cat <<'EOF' > /etc/sysctl.d/99-tailscale.conf
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
EOF
sysctl -p /etc/sysctl.d/99-tailscale.conf
