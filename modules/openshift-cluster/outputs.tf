output "dns_label" {
  description = "The derived DNS label (e.g. \"hub.se-dev\" or \"workload0.se-dev\"), used as this cluster's identity elsewhere (OIDC issuer path, Secrets Manager prefix)."
  value       = local.dns_label
}
