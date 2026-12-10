# --- SSH key ---
resource "digitalocean_ssh_key" "default" {
  name       = "wedding-deploy-key"
  public_key = var.ssh_public_key
}

# --- Container registry ---
# DO registry names are globally unique across ALL accounts. Use a specific name.
resource "digitalocean_container_registry" "wedding" {
  name                   = "carlaochfrodi"
  region                 = var.do_region
  subscription_tier_slug = "starter"
}

# --- Droplet ---
resource "digitalocean_droplet" "wedding" {
  name     = "wedding-backend"
  region   = var.do_region
  size     = var.droplet_size
  image    = "ubuntu-24-04-x64"
  ssh_keys = [digitalocean_ssh_key.default.fingerprint]
  user_data = templatefile("${path.module}/cloud-init.yaml.tftpl", {
    do_token              = var.do_token
    resend_api_key        = var.resend_api_key
    admin_password        = var.admin_password
    translator_password   = var.translator_password
    session_secret        = var.session_secret
    resend_from           = var.resend_from
    resend_to             = var.resend_to
    cors_allowed_origins  = var.cors_allowed_origins
    domain                = var.domain
    registry_server       = digitalocean_container_registry.wedding.endpoint
    registry_server_url   = digitalocean_container_registry.wedding.server_url
    r2_access_key_id      = var.r2_access_key_id
    r2_secret_access_key  = var.r2_secret_access_key
    r2_account_id         = var.r2_account_id
    healthchecks_ping_url = var.healthchecks_ping_url
  })

  lifecycle {
    # The running droplet is already correctly provisioned (volume mounted at
    # /mnt/data, pull timer, backups). Don't let later cloud-init text edits
    # force a destroy/recreate of prod as a side-effect of an unrelated apply.
    # Apply a genuine cloud-init change deliberately: tofu apply -replace=... .
    ignore_changes = [user_data]
  }
}

# --- Reserved IP (stable across droplet recreation) ---
# Decoupled into IP + assignment so the assignment waits for the droplet to be
# idle (volume attach pending event) before assigning. The assignment resource
# has built-in retry/wait logic; the combined resource does not.
resource "digitalocean_reserved_ip" "wedding" {
  region = var.do_region
}

resource "digitalocean_reserved_ip_assignment" "wedding" {
  ip_address = digitalocean_reserved_ip.wedding.ip_address
  droplet_id = digitalocean_droplet.wedding.id

  depends_on = [digitalocean_volume_attachment.data]
}

# --- Volume for SQLite persistence ---
resource "digitalocean_volume" "data" {
  region                  = var.do_region
  name                    = "wedding-data"
  size                    = 1
  initial_filesystem_type = "ext4"
  description             = "SQLite data volume for wedding backend"
}

resource "digitalocean_volume_attachment" "data" {
  droplet_id = digitalocean_droplet.wedding.id
  volume_id  = digitalocean_volume.data.id
}

# --- Firewall ---
resource "digitalocean_firewall" "wedding" {
  name        = "wedding-firewall"
  droplet_ids = [digitalocean_droplet.wedding.id]

  inbound_rule {
    protocol         = "tcp"
    port_range       = "22"
    source_addresses = [var.ssh_allowed_ip]
  }

  inbound_rule {
    protocol         = "tcp"
    port_range       = "80"
    source_addresses = ["0.0.0.0/0", "::/0"]
  }

  inbound_rule {
    protocol         = "tcp"
    port_range       = "443"
    source_addresses = ["0.0.0.0/0", "::/0"]
  }

  outbound_rule {
    protocol              = "tcp"
    port_range            = "all"
    destination_addresses = ["0.0.0.0/0", "::/0"]
  }

  outbound_rule {
    protocol              = "udp"
    port_range            = "all"
    destination_addresses = ["0.0.0.0/0", "::/0"]
  }
}

# --- Cloudflare R2 bucket for backups (free tier, zero egress) ---
resource "cloudflare_r2_bucket" "backups" {
  account_id   = var.cloudflare_account_id
  name         = "wedding-backups"
  location     = "weur"
  jurisdiction = "eu"
}

resource "cloudflare_r2_bucket_lifecycle" "backups" {
  account_id  = var.cloudflare_account_id
  bucket_name = cloudflare_r2_bucket.backups.name
  rules = [{
    id      = "expire-old-backups"
    enabled = true
    conditions = {
      prefix = ""
    }
    delete_objects_transition = {
      condition = {
        max_age = 30
        type    = "Age"
      }
    }
  }]
}

# --- Cloudflare Pages project (direct upload, no git connection) ---
resource "cloudflare_pages_project" "wedding" {
  account_id        = var.cloudflare_account_id
  name              = var.pages_project_name
  production_branch = "main"

  deployment_configs = {
    preview = {
      env_vars = {
        PUBLIC_API_URL = {
          type  = "plain_text"
          value = "https://api.${var.domain}"
        }
      }
    }
    production = {
      env_vars = {
        PUBLIC_API_URL = {
          type  = "plain_text"
          value = "https://api.${var.domain}"
        }
      }
    }
  }
}

# --- DNS: apex CNAME → pages.dev (Cloudflare Pages custom domain) ---
resource "cloudflare_dns_record" "apex" {
  zone_id = var.cloudflare_zone_id
  name    = "@"
  content = "${var.pages_project_name}.pages.dev"
  type    = "CNAME"
  proxied = true
  ttl     = 1

  depends_on = [cloudflare_pages_project.wedding]
}

# --- Bind custom domain (apex) to the Pages project ---
resource "cloudflare_pages_domain" "main" {
  account_id   = var.cloudflare_account_id
  project_name = cloudflare_pages_project.wedding.name
  name         = var.domain

  depends_on = [cloudflare_dns_record.apex]
}

# --- DNS: api. subdomain → droplet (DNS-only so Caddy does TLS) ---
resource "cloudflare_dns_record" "api" {
  zone_id = var.cloudflare_zone_id
  name    = "api"
  content = digitalocean_reserved_ip.wedding.ip_address
  type    = "A"
  proxied = false
  ttl     = 1
}

# --- DNS: Resend (email) domain verification ---
# Lets Resend send RSVP notifications from rsvp@carlaochfrodi.wedding.
# MAIL FROM (MX) + SPF live on the "send" subdomain; DMARC on _dmarc.
resource "cloudflare_dns_record" "resend_mx" {
  zone_id  = var.cloudflare_zone_id
  name     = "send"
  type     = "MX"
  content  = "feedback-smtp.eu-west-1.amazonses.com"
  priority = 10
  proxied  = false
  ttl      = 1
}

resource "cloudflare_dns_record" "resend_spf" {
  zone_id = var.cloudflare_zone_id
  name    = "send"
  type    = "TXT"
  content = "v=spf1 include:amazonses.com ~all"
  proxied = false
  ttl     = 1
}

resource "cloudflare_dns_record" "resend_dkim" {
  zone_id = var.cloudflare_zone_id
  name    = "resend._domainkey"
  type    = "TXT"
  content = "p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDZnpEwv//6BROq5SExfXcjXOrGDrN6JQQZPmjsZmIAvvD7vYT0d7y4a0ZyD6z8Rxc06lMBfTZHBHSAGIPb4VvPWCeQsstyPsct1IdPgZy57ubaV5J/4jaH9pY4pJ6NS12mCB+v0ixfrM4BNKfr0xG5XiVmxZdtVRpaEnfMCm8oBQIDAQAB"
  proxied = false
  ttl     = 1
}

resource "cloudflare_dns_record" "resend_dmarc" {
  zone_id = var.cloudflare_zone_id
  name    = "_dmarc"
  type    = "TXT"
  # p=quarantine tells receivers to junk mail that fails SPF/DKIM alignment,
  # protecting the domain from spoofing. No rua= aggregate reports, because
  # outbound deliverability is monitored via the Resend dashboard instead. Move to
  # p=reject once mail flow is confirmed clean. Takes effect only on `tofu apply`.
  content = "v=DMARC1; p=quarantine;"
  proxied = false
  ttl     = 1
}

# --- Inbound mail: Migadu hosts the mailboxes for @carlaochfrodi.wedding ---
# The account and the domain itself are created by hand in the Migadu dashboard,
# since the provider cannot manage them. Everything else is declared here.
# Outbound Resend records live on the "send" subdomain and do not conflict.

resource "cloudflare_dns_record" "migadu_verify" {
  zone_id = var.cloudflare_zone_id
  name    = var.domain
  type    = "TXT"
  content = "hosted-email-verify=${var.migadu_verification}"
  proxied = false
  ttl     = 1
}

resource "cloudflare_dns_record" "migadu_mx" {
  for_each = { aspmx1 = 10, aspmx2 = 20 }

  zone_id  = var.cloudflare_zone_id
  name     = var.domain
  type     = "MX"
  content  = "${each.key}.migadu.com"
  priority = each.value
  proxied  = false
  ttl      = 1
}

resource "cloudflare_dns_record" "migadu_spf" {
  zone_id = var.cloudflare_zone_id
  name    = var.domain
  type    = "TXT"
  content = "v=spf1 include:spf.migadu.com -all"
  proxied = false
  ttl     = 1
}

resource "cloudflare_dns_record" "migadu_dkim" {
  for_each = toset(["key1", "key2", "key3"])

  zone_id = var.cloudflare_zone_id
  name    = "${each.key}._domainkey.${var.domain}"
  type    = "CNAME"
  content = "${each.key}.${var.domain}._domainkey.migadu.com"
  proxied = false
  ttl     = 1
}

# Lets mail apps configure themselves from just the address and password.
resource "cloudflare_dns_record" "migadu_autoconfig" {
  zone_id = var.cloudflare_zone_id
  name    = "autoconfig.${var.domain}"
  type    = "CNAME"
  content = "autoconfig.migadu.com"
  proxied = false
  ttl     = 1
}

resource "cloudflare_dns_record" "migadu_autodiscover" {
  zone_id = var.cloudflare_zone_id
  name    = "_autodiscover._tcp.${var.domain}"
  type    = "SRV"
  ttl     = 1
  # Cloudflare mirrors the SRV priority at the top level, so set it here too.
  priority = 0
  data = {
    priority = 0
    weight   = 1
    port     = 443
    target   = "autodiscover.migadu.com"
  }
}

# Migadu emails the invitation to toast_invite_email, where the toastmasters set
# their own password, so no password is kept in this config or in state.
resource "migadu_mailbox" "toast" {
  name                    = "Toastmasters"
  domain_name             = var.domain
  local_part              = "toast"
  password_method         = "invitation"
  password_recovery_email = var.toast_invite_email

  # The provider sends false for any unset flag instead of Migadu's defaults.
  may_receive     = true
  may_send        = true
  may_access_imap = true
}
