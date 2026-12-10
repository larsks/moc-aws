locals {
  dns_label = var.cluster_name == "hub" ? "hub.${var.environment_name}" : "${var.cluster_name}.${var.environment_name}"
}

resource "aws_route53_record" "api" {
  zone_id = var.zone_id
  name    = "api.${local.dns_label}.massopen.cloud"
  type    = "A"
  ttl     = 300
  records = [var.api_ip]
}

resource "aws_route53_record" "api_int" {
  zone_id = var.zone_id
  name    = "api-int.${local.dns_label}.massopen.cloud"
  type    = "A"
  ttl     = 300
  records = [var.api_int_ip]
}

resource "aws_route53_record" "apps_wildcard" {
  zone_id = var.zone_id
  name    = "*.apps.${local.dns_label}.massopen.cloud"
  type    = "A"
  ttl     = 300
  records = [var.apps_ip]
}

resource "aws_route53_record" "s3" {
  count   = var.s3_ip == null ? 0 : 1
  zone_id = var.zone_id
  name    = "s3.${local.dns_label}.massopen.cloud"
  type    = "A"
  ttl     = 300
  records = [var.s3_ip]
}

resource "aws_route53_record" "hcp_wildcard" {
  count   = var.role == "hub" && var.hcp_ip != null ? 1 : 0
  zone_id = var.zone_id
  name    = "*.hcp.${local.dns_label}.massopen.cloud"
  type    = "A"
  ttl     = 300
  records = [var.hcp_ip]
}

resource "aws_route53_record" "hcp_int_wildcard" {
  count   = var.role == "hub" && var.hcp_int_ip != null ? 1 : 0
  zone_id = var.zone_id
  name    = "*.hcp-int.${local.dns_label}.massopen.cloud"
  type    = "A"
  ttl     = 300
  records = [var.hcp_int_ip]
}

module "cert_manager_policy" {
  source             = "../iam-policy/cert-manager-route53"
  zone_arn           = var.zone_arn
  cluster_subdomain  = "${local.dns_label}.massopen.cloud"
  policy_name        = "cert-manager-${replace(local.dns_label, ".", "-")}-massopen-cloud"
  policy_description = "modify records in ${local.dns_label}.massopen.cloud for dns01 challenges."
}

module "openshift_oidc" {
  source                       = "../openshift-oidc"
  cluster_name                 = local.dns_label
  oidc_bucket_domain_name      = var.oidc_bucket_domain_name
  cert_manager_policy_arn      = module.cert_manager_policy.policy_arn
  eso_readable_secret_prefixes = var.eso_readable_secret_prefixes
  eso_writable_secret_prefixes = var.eso_writable_secret_prefixes
  service_account_roles        = var.service_account_roles
}
