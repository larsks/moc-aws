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
