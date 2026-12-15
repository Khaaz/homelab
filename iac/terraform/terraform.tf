terraform {
  required_version = ">= 1.8.0"

  # https://github.com/bpg/terraform-provider-proxmox
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.125.2"
    }
    toml = {
      source  = "Tobotimus/toml"
      version = "~> 0.3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9.1"
    }
  }
}
