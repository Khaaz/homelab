resource "proxmox_virtual_environment_file" "vendordata" {
  content_type = "snippets"
  datastore_id = var.proxmox_datastore_id
  node_name    = var.proxmox_node

  source_raw {
    file_name = "${var.vm_name}-vendordata.yml"
    data = templatefile("${path.root}/cloud-init/vendor-data.tpl.yml", {
      packages = concat(
        var.vm_cfg.config.docker ? [
          "docker",
          "docker-cli-compose"
        ] : [],
        length(coalesce(var.vm_cfg.nas, [])) > 0 ? [
          "nfs-utils",
          "nfs-utils-openrc"
        ] : []
      )
      write_files = concat(
        var.nft_rules_config != null ? [{
          path        = "/etc/nftables.d/firewall.nft"
          permissions = "0644"
          encoding    = "b64"
          content     = base64encode(var.nft_rules_config)
        }] : [],
        length(coalesce(var.vm_cfg.config.routes, [])) > 0 ? [{
          path        = "/etc/init.d/routes"
          permissions = "0755"
          encoding    = "b64"
          content     = base64encode(join("\n", concat(
            [
              "#!/sbin/openrc-run",
              "",
              "description=\"Static routes\"",
              "command=\"/bin/true\"",
              "",
              "depend() {",
              "  need net",
              "}",
              "",
              "start() {",
              "  ebegin \"Applying static routes\"",
            ],
            [for route in coalesce(var.vm_cfg.config.routes, []) : "  /sbin/ip route replace ${route.network} via ${route.via}"],
            [
              "  eend $?",
              "}",
              ""
            ]
          )))
        }] : [],
        var.init_script != null ? [{
          path        = "/root/init_script.sh"
          permissions = "0755"
          encoding    = "b64"
          content     = base64encode(var.init_script)
        }] : [],
        [
          for name, content in var.init_scripts : {
            path        = "/root/init/${name}"
            permissions = "0755"
            encoding    = "b64"
            content     = base64encode(content)
          }
        ]
      )
      run_commands = concat(
        var.vm_cfg.config.router ? [
          "[ sysctl, -w, net.ipv4.ip_forward=1 ]",
          "echo \"net.ipv4.ip_forward=1\" >> /etc/sysctl.conf"
        ] : [],
        var.vm_cfg.config.docker ? [
          "[ rc-service, cgroups, start ]",
          "[ rc-update, add, docker, default ]",
          "[ rc-service, docker, start ]"
        ] : [],
        var.nft_rules_config != null ? [
          "[ rc-update, add, nftables, boot ]",
          "[ rc-service, nftables, start ]"
        ] : [],
        # Persist custom routes via dedicated OpenRC service
        length(coalesce(var.vm_cfg.config.routes, [])) > 0 ? [
          "[ rc-update, add, routes, boot ]",
          "[ rc-service, routes, start ]"
        ] : [],
        length(coalesce(var.vm_cfg.nas, [])) > 0 ? flatten([
          # Enable NFS client services
          [
            "[ rc-update, add, nfsmount, default ]"
          ],
          # Create NFS mount point and fstab entry for each share
          [
            for share in coalesce(var.vm_cfg.nas, []) : [
              "[ mkdir, -p, ${share.mount_path} ]",
              "echo \"${share.ip}:${share.nfs_export} ${share.mount_path} nfs4 _netdev,vers=4.2,timeo=50,retrans=2,nofail 0 0\" >> /etc/fstab"
            ]
          ],
          # Mount the NFS shares
          [
            "[ mount, -a ]"
          ]
        ]) : [],
        var.init_script != null ? [
          "[ /root/init_script.sh ]",
          "[ rm, /root/init_script.sh ]"
        ] : [],
        length(var.init_scripts) > 0 ? [
          "[ rm, -rf, /root/init ]"
        ] : []
      )
    })
  }
}
