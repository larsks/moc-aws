variable "name" {
  type        = string
  description = "Environment slug. The hosted zone is \"<name>.massopen.cloud\"."
  nullable    = false
}

variable "oidc_bucket_domain_name" {
  type        = string
  description = "Regional domain name of the shared OIDC discovery S3 bucket."
  nullable    = false
}

variable "parent_zone_id" {
  type        = string
  description = "Zone ID of the massopen.cloud hosted zone, for the delegation NS record."
  nullable    = false
}

variable "hub" {
  description = "The environment's hub cluster."
  type = object({
    api_ip     = string
    apps_ip    = string
    api_int_ip = optional(string)
    s3_ip      = optional(string)
    hcp_ip     = optional(string)
    hcp_int_ip = optional(string)

    eso_readable_secret_prefixes = optional(list(string), [])
    eso_writable_secret_prefixes = optional(list(string), [])
    service_account_roles = optional(map(object({
      namespace       = string
      service_account = string
      policy_arns     = list(string)
    })), {})
  })
  nullable = false
}

variable "clusters" {
  description = "Clusters this environment's hub manages, keyed by cluster name."
  type = map(object({
    role       = string
    api_ip     = string
    apps_ip    = string
    api_int_ip = optional(string)
    s3_ip      = optional(string)

    eso_readable_secret_prefixes = optional(list(string), [])
    eso_writable_secret_prefixes = optional(list(string), [])
    service_account_roles = optional(map(object({
      namespace       = string
      service_account = string
      policy_arns     = list(string)
    })), {})
  }))
  default = {}

  validation {
    condition     = alltrue([for c in values(var.clusters) : contains(["hosted", "standalone"], c.role)])
    error_message = "clusters[*].role must be \"hosted\" or \"standalone\"."
  }

  validation {
    condition     = !contains(keys(var.clusters), "hub")
    error_message = "clusters cannot use the key \"hub\" -- it is reserved for the environment's hub cluster and would silently override it."
  }

  validation {
    condition = alltrue([
      for name, cfg in var.clusters : cfg.role != "hosted" || (var.hub.hcp_ip != null && var.hub.hcp_int_ip != null)
    ])
    error_message = "One or more clusters[*] has role = \"hosted\", but hub.hcp_ip/hub.hcp_int_ip are not both set."
  }
}
