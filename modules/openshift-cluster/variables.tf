variable "environment_name" {
  type        = string
  description = "The environment this cluster belongs to (e.g. \"se-dev\"). Used to derive the cluster's DNS label."
  nullable    = false
}

variable "zone_id" {
  type        = string
  description = "Zone ID of the environment's hosted zone, where this cluster's Route53 records are created."
  nullable    = false
}

variable "zone_arn" {
  type        = string
  description = "ARN of the environment's hosted zone, passed through to the cert-manager policy module."
  nullable    = false
}

variable "cluster_name" {
  type        = string
  description = "This cluster's name within the environment. Use \"hub\" for the environment's hub cluster."
  nullable    = false
}

variable "role" {
  type        = string
  description = "One of \"hub\", \"hosted\", \"standalone\"."
  nullable    = false

  validation {
    condition     = contains(["hub", "hosted", "standalone"], var.role)
    error_message = "role must be \"hub\", \"hosted\", or \"standalone\"."
  }
}

variable "api_ip" {
  type        = string
  description = "External API VIP."
  nullable    = false
}

variable "api_int_ip" {
  type        = string
  description = "Internal API VIP. Callers should pass api_ip here when no separate internal address exists."
  nullable    = false
}

variable "apps_ip" {
  type        = string
  description = "Default ingress wildcard VIP."
  nullable    = false
}

variable "s3_ip" {
  type        = string
  description = "Object-storage proxy VIP. Omit (null) if this cluster runs no object-storage proxy."
  default     = null

  validation {
    condition     = var.s3_ip == null || var.s3_ip != ""
    error_message = "s3_ip must be null (omitted) to skip the s3 record, not an empty string."
  }
}

variable "hcp_ip" {
  type        = string
  description = "HyperShift hosted-cluster ingress external wildcard VIP. Only meaningful when role = \"hub\"."
  default     = null
}

variable "hcp_int_ip" {
  type        = string
  description = "HyperShift hosted-cluster ingress internal wildcard VIP. Only meaningful when role = \"hub\"."
  default     = null
}

variable "oidc_bucket_domain_name" {
  type        = string
  description = "Regional domain name of the shared S3 bucket hosting OIDC discovery documents."
  nullable    = false
}

variable "eso_readable_secret_prefixes" {
  type        = list(string)
  description = "List of additional Secrets Manager name prefixes that ESO is allowed to read."
  default     = []
}

variable "eso_writable_secret_prefixes" {
  type        = list(string)
  description = "List of Secrets Manager name prefixes that ESO is allowed to create."
  default     = []
}

variable "service_account_roles" {
  type = map(object({
    namespace       = string
    service_account = string
    policy_arns     = list(string)
  }))
  description = "Map of arbitrary Kubernetes service accounts to IAM roles."
  default     = {}
}
