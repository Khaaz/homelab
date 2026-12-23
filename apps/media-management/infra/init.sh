#!/bin/sh

# enable tun module: /dev/net/tun for Gluetun VPN
modprobe tun
echo "tun" >> /etc/modules

"$(dirname "$0")/init/create_dirs.sh" /mnt/data
