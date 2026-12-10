terraform {
  required_version = ">= 1.12.3"

  required_providers {
    digitalocean = {
      source  = "digitalocean/digitalocean"
      version = "~> 2.93.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
    migadu = {
      source  = "metio/migadu"
      version = "~> 2026.12"
    }
  }
}

provider "digitalocean" {
  token = var.do_token
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

provider "migadu" {
  username = var.migadu_username
  token    = var.migadu_token
}
