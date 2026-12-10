output "zone_id" {
  value = aws_route53_zone.this.zone_id
}

output "zone_arn" {
  value = aws_route53_zone.this.arn
}

output "zone_name" {
  value = aws_route53_zone.this.name
}

output "name_servers" {
  value = aws_route53_zone.this.name_servers
}

output "cluster_oidc_role_arns" {
  description = "Map of cluster name (\"hub\" plus every key in var.clusters) to its ESO and cert-manager role ARNs."
  value = {
    for name, c in module.cluster : name => {
      eso_role_arn              = c.eso_role_arn
      cert_manager_role_arn     = c.cert_manager_role_arn
      oidc_issuer_url           = c.oidc_issuer_url
      secret_arn                = c.secret_arn
      service_account_role_arns = c.service_account_role_arns
    }
  }
}
