# `openshift-environment` module Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the `openshift-cluster` and `openshift-environment` OpenTofu modules so that describing a new OpenShift environment (hub + any number of clusters it manages) is one module block plus a map, instead of hand-written entries spread across `hosted-zones.tf`, `cert-manager-policies.tf`, and `main.tf`.

**Architecture:** `openshift-cluster` is a small internal module: given a zone, an environment name, a cluster name/role, and some IPs, it derives the ADR-naming-scheme DNS label and creates that cluster's Route53 records, cert-manager IAM policy, and `openshift-oidc` bundle (reusing the existing `modules/openshift-oidc` and `modules/iam-policy/cert-manager-route53` modules unchanged). `openshift-environment` is the public module: it creates the environment's hosted zone and the parent-zone delegation record, builds a homogeneous map of the hub plus every entry in a `clusters` variable, and calls `openshift-cluster` once per entry via `for_each`.

**Tech Stack:** OpenTofu (HCL), AWS provider `~> 5.0` (already pinned at the repo root).

**Spec:** `docs/superpowers/specs/2026-12-09-openshift-environment-module-design.md`

## Global Constraints

- Targets new environments only (e.g. `se-dev`). Do not modify `oac`, `oac-dev`, `se`, `se-prod-hub`, `se-core`, or any existing `hosted-zones.tf`/`cert-manager-policies.tf`/`main.tf` entries.
- Reuse `modules/openshift-oidc` and `modules/iam-policy/cert-manager-route53` unchanged — do not modify either module's files.
- No `external-dns` IAM wiring and no ACM certificate resources anywhere in the new modules.
- Every `for_each` map must be homogeneous (every entry has the same key set) via the repo's established `merge(defaults, entry)` pattern — see `openshift_oidc_cluster_defaults` in `main.tf:66-73` for precedent.
- `aws_route53_zone.this` must get a non-empty, non-generic `comment` — `policy/require_hosted_zone_comment.rego` rejects a missing comment or the literal string `"Managed by Terraform"`.
- `api_int_ip` defaults to `api_ip` when omitted; `s3_ip` is optional and skips its record when omitted (`count`-gated); `hcp_ip`/`hcp_int_ip` are hub-only, optional, and skip their wildcard records when omitted.
- `api-int` is created unconditionally for every role (hub, hosted, standalone) — no `count` gate on it.
- A `clusters` entry with `role = "hosted"` is only valid if the environment's `hub` has both `hcp_ip` and `hcp_int_ip` set.
- `cluster_oidc_role_arns` output is keyed by the `clusters`/`hub` map key (e.g. `"workload0"`, `"hub"`), never the derived DNS label.
- `openshift-environment` takes `parent_zone_id` as an input (the caller passes `aws_route53_zone.this["massopen.cloud"].zone_id`); the module never looks up the parent zone itself via a data source.

## Review Focus

- A `clusters` entry with `role` outside `"hosted"`/`"standalone"` must be rejected by variable validation, not silently accepted or type-errored deep in a submodule.
- A `hosted` cluster declared under a `hub` missing `hcp_ip`/`hcp_int_ip` must be rejected with a clear message, not a confusing downstream `null` dereference.
- Omitting `s3_ip` on a cluster must produce zero `aws_route53_record.s3` resources for that instance, not an empty-string record.
- Omitting `api_int_ip` must plan the same address as `api_ip`, not a `null`/empty record.
- Adding a second entry to `clusters` must not cause any attribute on the first entry (or the hub) to show as "known after apply" — the regression the homogeneous-map constraint exists to prevent.

---

## Task 1: `openshift-cluster` module — DNS records

**Files:**
- Remove: `modules/openshift-cluster/variables.tf` (stray incomplete stub — `type = object` with no attributes, not part of this design; delete and rebuild the module from scratch in this task)
- Create: `modules/openshift-cluster/variables.tf`
- Create: `modules/openshift-cluster/main.tf`
- Create: `modules/openshift-cluster/outputs.tf`

**Interfaces:**
- Consumes: nothing from other tasks.
- Produces (for Task 2 and Task 3 to consume):
  - Variables: `environment_name` (string), `zone_id` (string), `zone_arn` (string), `cluster_name` (string — the map key, `"hub"` or a cluster name), `role` (string, one of `"hub"`, `"hosted"`, `"standalone"`), `api_ip` (string), `api_int_ip` (string), `apps_ip` (string), `s3_ip` (string, nullable), `hcp_ip` (string, nullable), `hcp_int_ip` (string, nullable), `oidc_bucket_domain_name` (string), `eso_readable_secret_prefixes` (list(string)), `eso_writable_secret_prefixes` (list(string)), `service_account_roles` (map(object({ namespace = string, service_account = string, policy_arns = list(string) }))).
  - `local.dns_label` = `cluster_name == "hub" ? "hub.${environment_name}" : "${cluster_name}.${environment_name}"` — Task 2 and 3 rely on this being exposed implicitly through the module's own resource names; no output needed for it in this task.

- [ ] **Step 1: Remove the stray stub**

```bash
rm modules/openshift-cluster/variables.tf
```

- [ ] **Step 2: Write `modules/openshift-cluster/variables.tf`**

Declare the variables listed in Interfaces above. Use these exact defaults/nullability:

```hcl
variable "api_int_ip" {
  type        = string
  description = "Internal API VIP. Callers should pass api_ip here when no separate internal address exists."
  nullable    = false
}

variable "s3_ip" {
  type        = string
  description = "Object-storage proxy VIP. Omit (null) if this cluster runs no object-storage proxy."
  default     = null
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

variable "role" {
  type        = string
  description = "One of \"hub\", \"hosted\", \"standalone\"."
  nullable    = false

  validation {
    condition     = contains(["hub", "hosted", "standalone"], var.role)
    error_message = "role must be \"hub\", \"hosted\", or \"standalone\"."
  }
}
```

`api_ip`, `apps_ip`, `environment_name`, `cluster_name`, `zone_id`, `zone_arn`, `oidc_bucket_domain_name` are plain required strings (`nullable = false`, no default). `eso_readable_secret_prefixes`/`eso_writable_secret_prefixes` default to `[]`; `service_account_roles` defaults to `{}` — copy the object type verbatim from `modules/openshift-oidc/variables.tf:28-35`.

- [ ] **Step 3: Write `modules/openshift-cluster/main.tf`**

```hcl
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
```

Leave the cert-manager-policy and openshift-oidc module calls for Task 2 — this task is DNS records only, so it can be validated and committed independently.

- [ ] **Step 4: Write `modules/openshift-cluster/outputs.tf`**

```hcl
output "dns_label" {
  description = "The derived DNS label (e.g. \"hub.se-dev\" or \"workload0.se-dev\"), used as this cluster's identity elsewhere (OIDC issuer path, Secrets Manager prefix)."
  value       = local.dns_label
}
```

(`eso_role_arn`/`cert_manager_role_arn` outputs are added in Task 2, once the submodule calls that produce them exist.)

- [ ] **Step 5: Format and validate**

Run: `cd modules/openshift-cluster && tofu fmt -check && tofu init -backend=false && tofu validate`
Expected: `fmt` prints nothing (already formatted); `validate` reports `Success! The configuration is valid.`

- [ ] **Step 6: Commit**

```bash
git add modules/openshift-cluster/
git commit -m "Add DNS records to the openshift-cluster module"
```

---

## Task 2: `openshift-cluster` module — cert-manager policy and OIDC/ESO bundle

**Files:**
- Modify: `modules/openshift-cluster/main.tf`
- Modify: `modules/openshift-cluster/outputs.tf`

**Interfaces:**
- Consumes: `local.dns_label` from Task 1; `modules/iam-policy/cert-manager-route53` (inputs `zone_arn`, `policy_name`, `policy_description`, `cluster_subdomain`; output `policy_arn` — see `modules/iam-policy/cert-manager-route53/variables.tf` and its `outputs.tf`); `modules/openshift-oidc` (inputs `cluster_name`, `oidc_bucket_domain_name`, `cert_manager_policy_arn`, `eso_readable_secret_prefixes`, `eso_writable_secret_prefixes`, `service_account_roles`; outputs `eso_role_arn`, `cert_manager_role_arn` — see `modules/openshift-oidc/variables.tf` and `modules/openshift-oidc/outputs.tf`).
- Produces (for Task 3): outputs `eso_role_arn` (string) and `cert_manager_role_arn` (string) on `openshift-cluster`.

- [ ] **Step 1: Add the two submodule calls to `modules/openshift-cluster/main.tf`**

```hcl
module "cert_manager_policy" {
  source              = "../iam-policy/cert-manager-route53"
  zone_arn            = var.zone_arn
  cluster_subdomain   = "${local.dns_label}.massopen.cloud"
  policy_name         = "cert-manager-${replace(local.dns_label, ".", "-")}-massopen-cloud"
  policy_description  = "modify records in ${local.dns_label}.massopen.cloud for dns01 challenges."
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
```

`iam-policy/cert-manager-route53`'s output is named `policy_arn` (confirmed in `modules/iam-policy/cert-manager-route53/outputs.tf`); reference it exactly as `module.cert_manager_policy.policy_arn` above.

- [ ] **Step 2: Add the two outputs to `modules/openshift-cluster/outputs.tf`**

```hcl
output "eso_role_arn" {
  description = "ARN of this cluster's ESO IAM role."
  value       = module.openshift_oidc.eso_role_arn
}

output "cert_manager_role_arn" {
  description = "ARN of this cluster's cert-manager IAM role."
  value       = module.openshift_oidc.cert_manager_role_arn
}
```

- [ ] **Step 3: Format and validate**

Run: `cd modules/openshift-cluster && tofu fmt -check && tofu validate`
Expected: `Success! The configuration is valid.`

- [ ] **Step 4: Commit**

```bash
git add modules/openshift-cluster/
git commit -m "Wire cert-manager policy and openshift-oidc bundle into openshift-cluster"
```

---

## Task 3: `openshift-environment` module

**Files:**
- Create: `modules/openshift-environment/variables.tf`
- Create: `modules/openshift-environment/main.tf`
- Create: `modules/openshift-environment/outputs.tf`

**Interfaces:**
- Consumes: `openshift-cluster` from Tasks 1-2 (variables listed in Task 1's Interfaces; outputs `dns_label`, `eso_role_arn`, `cert_manager_role_arn`).
- Produces: the public module interface used by the root (`name`, `oidc_bucket_domain_name`, `parent_zone_id`, `hub`, `clusters` inputs; `zone_id`, `zone_arn`, `zone_name`, `name_servers`, `cluster_oidc_role_arns` outputs) — this is the end of the chain, nothing downstream in this plan consumes it.

- [ ] **Step 1: Write `modules/openshift-environment/variables.tf`**

```hcl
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
}
```

- [ ] **Step 2: Write `modules/openshift-environment/main.tf`**

```hcl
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
    api_int_ip                    = null
    s3_ip                         = null
    hcp_ip                        = null
    hcp_int_ip                    = null
    eso_readable_secret_prefixes  = []
    eso_writable_secret_prefixes  = []
    service_account_roles         = {}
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

  source                        = "../openshift-cluster"
  environment_name              = var.name
  zone_id                       = aws_route53_zone.this.zone_id
  zone_arn                      = aws_route53_zone.this.arn
  cluster_name                  = each.key
  role                          = each.value.role
  api_ip                        = each.value.api_ip
  api_int_ip                    = coalesce(each.value.api_int_ip, each.value.api_ip)
  apps_ip                       = each.value.apps_ip
  s3_ip                         = each.value.s3_ip
  hcp_ip                        = each.value.hcp_ip
  hcp_int_ip                    = each.value.hcp_int_ip
  oidc_bucket_domain_name       = var.oidc_bucket_domain_name
  eso_readable_secret_prefixes  = each.value.eso_readable_secret_prefixes
  eso_writable_secret_prefixes  = each.value.eso_writable_secret_prefixes
  service_account_roles         = each.value.service_account_roles
}

check "hosted_clusters_need_hub_hcp" {
  assert {
    condition = (
      length([for name, cfg in var.clusters : name if cfg.role == "hosted"]) == 0
    ) || (var.hub.hcp_ip != null && var.hub.hcp_int_ip != null)
    error_message = "One or more clusters[*] has role = \"hosted\", but hub.hcp_ip/hub.hcp_int_ip are not both set."
  }
}
```

`cfg.api_int_ip`/`cfg.s3_ip` etc. being `optional(...)` with no default in the *variable* type still means an omitted key reads as `null` once merged with `local.cluster_defaults`, since the merge happens after OpenTofu has already applied the object type's own per-attribute optional defaults — the `coalesce` above is what actually turns a `null` `api_int_ip` into `api_ip`. Double check this resolves exactly as described when writing it; the point to preserve is that no entry in `local.cluster_instances` is missing a key the others have.

- [ ] **Step 3: Write `modules/openshift-environment/outputs.tf`**

```hcl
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
      eso_role_arn           = c.eso_role_arn
      cert_manager_role_arn  = c.cert_manager_role_arn
    }
  }
}
```

- [ ] **Step 4: Format and validate**

Run: `cd modules/openshift-environment && tofu fmt -check && tofu init -backend=false && tofu validate`
Expected: `Success! The configuration is valid.`

- [ ] **Step 5: Commit**

```bash
git add modules/openshift-environment/
git commit -m "Add the openshift-environment module"
```

---

## Task 4: Integration verification, docs, and policy checks

**Files:**
- Create (temporary, scratchpad only, not committed): a throwaway root module under the session scratchpad directory that calls `modules/openshift-environment` with fake IPs and fake AWS credentials, to exercise the five Review Focus behaviors with `tofu plan`.
- Modify (generated, not hand-edited): `modules/openshift-cluster/README.md`, `modules/openshift-environment/README.md`, and the repo's top-level `REFERENCE.md` (via `terraform-docs`, same as every existing module).

**Interfaces:**
- Consumes: the finished `openshift-environment` public interface from Task 3.
- Produces: nothing further downstream — this is the final task.

- [ ] **Step 1: Write the scratch integration config**

In the scratchpad directory (not under `moc-aws`), create `main.tf`:

```hcl
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region                      = "us-east-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

resource "aws_route53_zone" "parent" {
  name    = "massopen.cloud"
  comment = "fake parent zone for integration plan"
}

module "se_dev" {
  source                  = "<absolute path to moc-aws>/modules/openshift-environment"
  name                    = "se-dev"
  oidc_bucket_domain_name = "oidc.s3.us-east-1.amazonaws.com"
  parent_zone_id          = aws_route53_zone.parent.zone_id

  hub = {
    api_ip     = "10.20.1.10"
    apps_ip    = "10.20.1.11"
    hcp_ip     = "10.20.1.12"
    hcp_int_ip = "10.20.1.13"
  }

  clusters = {
    workload0 = {
      role    = "hosted"
      api_ip  = "10.20.2.10"
      apps_ip = "10.20.2.11"
    }
    core = {
      role    = "standalone"
      api_ip  = "10.20.3.10"
      apps_ip = "10.20.3.11"
    }
  }
}
```

- [ ] **Step 2: Run the baseline plan and check the five Review Focus behaviors**

Run: `tofu init -backend=false && tofu plan -no-color`

Expected, read directly from the plan output:
- No `(known after apply)` on any attribute of the `hub`, `workload0`, or `core` cluster instances (confirms the homogeneous-map merge works with two clusters present).
- `module.se_dev.module.cluster["core"].aws_route53_record.s3` does not appear in the plan (no `s3_ip` was set for `core`).
- `module.se_dev.module.cluster["core"].aws_route53_record.api_int` plans an A record with value `10.20.3.10` (same as `api_ip`, confirming the default).
- `module.se_dev.module.cluster["workload0"].aws_route53_record.hcp_wildcard`/`hcp_int_wildcard` do not appear (hub-only resources, correctly absent on a `hosted` cluster entry).

- [ ] **Step 3: Check the "hosted requires hub HCP" failure path**

Temporarily edit the scratch config's `hub` block to remove `hcp_ip`/`hcp_int_ip`, keeping `workload0`'s `role = "hosted"`.
Run: `tofu plan -no-color`
Expected: plan fails with the `check "hosted_clusters_need_hub_hcp"` assertion's `error_message` text.
Revert the edit afterward.

- [ ] **Step 4: Check the invalid-role failure path**

Temporarily edit `workload0.role` to an invalid value (e.g. `"spoke"`).
Run: `tofu plan -no-color`
Expected: plan fails with the `clusters` variable's `validation` block error message.
Revert the edit afterward.

- [ ] **Step 5: Delete the scratch directory**

```bash
rm -rf <scratch directory>
```

- [ ] **Step 6: Generate module READMEs and check the hosted-zone comment policy**

Run, from the `moc-aws` repo root:

```bash
terraform-docs --config modules/.terraform-docs.yml modules/openshift-cluster
terraform-docs --config modules/.terraform-docs.yml modules/openshift-environment
terraform-docs .
```

Then confirm the new `aws_route53_zone.this` resource would pass `policy/require_hosted_zone_comment.rego`: its `comment` is `"OpenShift environment: ${var.name}"`, which is neither empty nor `"Managed by Terraform"`, so no plan-time check is needed beyond re-reading `modules/openshift-environment/main.tf:1-6` to confirm the literal wasn't changed since Task 3.

- [ ] **Step 7: Run the repo's own formatting check one more time across both new modules**

Run: `tofu fmt -check -recursive modules/openshift-cluster modules/openshift-environment`
Expected: no output (already formatted).

- [ ] **Step 8: Commit**

```bash
git add modules/openshift-cluster/README.md modules/openshift-environment/README.md REFERENCE.md
git commit -m "Generate docs for the new openshift-cluster/openshift-environment modules"
```

---

## Self-Review Notes

- **Spec coverage:** every section of the design doc maps to a task — module layout (Tasks 1-3), roles/validation (Task 3), variables (Task 3), what `openshift-cluster` creates (Tasks 1-2), outputs (Task 3), and the parent-zone delegation added in the follow-up revision (Task 3 Step 2). The root usage example from the spec is exercised directly in Task 4's scratch config.
- **Review Focus coverage:** all five listed behaviors are exercised with concrete `tofu plan` assertions in Task 4, Steps 2-4, rather than left as prose.
- **Not in this plan, by design:** actually instantiating `se-dev` (or any other real environment) in the repo's root `main.tf`. This plan builds and verifies the two modules; wiring a real environment into the root is a separate, later change once there are real IP addresses to put in it.
