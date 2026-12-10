output "dns_label" {
  description = "The derived DNS label (e.g. \"hub.se-dev\" or \"workload0.se-dev\"), used as this cluster's identity elsewhere (OIDC issuer path, Secrets Manager prefix)."
  value       = local.dns_label
}

output "eso_role_arn" {
  description = "ARN of this cluster's ESO IAM role."
  value       = module.openshift_oidc.eso_role_arn
}

output "cert_manager_role_arn" {
  description = "ARN of this cluster's cert-manager IAM role."
  value       = module.openshift_oidc.cert_manager_role_arn
}

output "oidc_issuer_url" {
  description = "This cluster's OIDC issuer URL (the S3 path used as its serviceAccountIssuer)."
  value       = module.openshift_oidc.oidc_issuer_url
}

output "secret_arn" {
  description = "ARN of the Secrets Manager secret containing this cluster's OIDC configuration."
  value       = module.openshift_oidc.secret_arn
}

output "service_account_role_arns" {
  description = "Map of this cluster's service_account_roles keys to the ARN of the IAM role created for each."
  value       = module.openshift_oidc.service_account_role_arns
}
