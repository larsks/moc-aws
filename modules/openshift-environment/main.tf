resource "aws_route53_zone" "this" {
  name          = "${var.name}.massopen.cloud"
  comment       = "OpenShift environment: ${var.name}"
  force_destroy = true
}

resource "aws_route53_record" "delegation" {
  zone_id = var.parent_zone_id
  name    = "${var.name}.massopen.cloud"
  type    = "NS"
  ttl     = 300
  records = [for ns in aws_route53_zone.this.name_servers : "${ns}."]
}

locals {
  # "role" is deliberately not here: var.hub has no role field (the hub
  # entry's role is hardcoded to "hub" below) and every var.clusters entry
  # already requires role as a non-optional field, so there is no case
  # where a default value for it would ever be used.
  cluster_defaults = {
    api_int_ip                   = null
    s3_ip                        = null
    hcp_ip                       = null
    hcp_int_ip                   = null
    eso_readable_secret_prefixes = []
    eso_writable_secret_prefixes = []
    service_account_roles        = {}
  }

  cluster_instances = merge(
    {
      hub = merge(local.cluster_defaults, var.hub, { role = "hub" })
    },
    {
      for name, cfg in var.clusters : name => merge(local.cluster_defaults, cfg)
    }
  )
}

module "cluster" {
  for_each = local.cluster_instances

  source                       = "../openshift-cluster"
  environment_name             = var.name
  zone_id                      = aws_route53_zone.this.zone_id
  zone_arn                     = aws_route53_zone.this.arn
  cluster_name                 = each.key
  role                         = each.value.role
  api_ip                       = each.value.api_ip
  api_int_ip                   = coalesce(each.value.api_int_ip, each.value.api_ip)
  apps_ip                      = each.value.apps_ip
  s3_ip                        = each.value.s3_ip
  hcp_ip                       = each.value.hcp_ip
  hcp_int_ip                   = each.value.hcp_int_ip
  oidc_bucket_domain_name      = var.oidc_bucket_domain_name
  eso_readable_secret_prefixes = each.value.eso_readable_secret_prefixes
  eso_writable_secret_prefixes = each.value.eso_writable_secret_prefixes
  service_account_roles        = each.value.service_account_roles
}

check "hosted_clusters_need_hub_hcp" {
  assert {
    condition = (length([for name, cfg in var.clusters : name if cfg.role == "hosted"]) == 0 ||
      (var.hub.hcp_ip != null && var.hub.hcp_int_ip != null)
    )
    error_message = "One or more clusters[*] has role = \"hosted\", but hub.hcp_ip/hub.hcp_int_ip are not both set."
  }
}
