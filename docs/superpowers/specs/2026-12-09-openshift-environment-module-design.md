# `openshift-environment` module design

## Intent and why

New OpenShift environments (`se-dev`, and future ones) follow the naming
scheme in [ops-docs ADR 2026-12-04, "Standardizing domain resource records
for OpenShift clusters"][adr]: one Route53 hosted zone per environment
(`<environment>.massopen.cloud`), a hub cluster at `hub.<environment>`, and
zero or more clusters it manages at `<cluster>.<environment>`.

Today, adding a cluster to `moc-aws` means hand-writing Route53 records in
`hosted-zones.tf`, a cert-manager IAM policy entry in
`cert-manager-policies.tf`, and an `openshift_oidc` cluster entry in
`main.tf` — three files, three places to get the naming consistent, with
every value spelled out literally. The ADR's point is that almost all of
that is derivable from the environment name, the cluster name, and its
role. This module is that derivation, expressed as Terraform/OpenTofu.

[adr]: ../../../ops-docs/adrs/2026-12-04-dns-management/README.md

This design assumes [MOC-issues #884][884] ("Migrate moc-dns repository
into moc-aws") has already landed: `massopen.cloud` itself is Tofu-managed
in this repo, not in `moc-dns`. The ADR calls the inability to automate
parent-zone delegation into `massopen.cloud` a solved-elsewhere problem
("What's still missing?"); with #884 done, it isn't elsewhere any more —
this module can create the delegation record itself, the same way
`hosted-zones.tf` already does for `se_prod_hub_delegation` and others
today.

[884]: https://github.com/CCI-MOC/MOC-issues/issues/884

## Goals

- Describing a new environment (hub + any number of clusters it manages)
  should require only values that can't be derived from the naming scheme
  or don't have a sane default: IP addresses, cluster names, roles, and the
  per-cluster ESO/service-account overrides that are already how
  `openshift_oidc_clusters` works today.
- Adding a cluster to an existing environment should be editing one map
  entry in one module block, not touching three files.
- Reuse the existing `modules/openshift-oidc` and
  `modules/iam-policy/cert-manager-route53` modules unchanged — they
  already do the OIDC/ESO/cert-manager-role and cert-manager-policy work
  correctly; this module's job is to stop hand-deriving their inputs.

## Non-goals / anti-goals

- Migrating `oac`, `oac-dev`, `se`, or `se-prod-hub`/`se-core` into this
  module. Those stay hand-written until a deliberate migration; `oac`'s
  hub clusters don't follow the naming scheme at all and will need a
  ground-up redeploy first.
- Managing `external-dns` IAM users/policies. The ADR's naming scheme is
  built so that hub and cluster records are static and Tofu-owned; there's
  no dynamic-DNS actor in this model that needs AWS credentials. If a
  specific future cluster genuinely needs it, that's a hand-written
  addition outside the module, same as today.
- Managing ACM certificates.
- A generic "any DNS layout" module. It hard-codes the ADR's naming
  scheme; it is not meant to express the legacy zone-per-feature layout.

## Constraints

- Must produce a homogeneous map for every `for_each` (the existing
  `openshift_oidc_clusters` pattern of `merge(defaults, {...})` per entry)
  to avoid OpenTofu's "known after apply" type-unification trap.
- Must not touch the shared `aws_s3_bucket.oac_oidc` OIDC bucket or any
  existing cluster's resources; it's purely additive, scoped to a single
  new hosted zone per module instance.

## Approaches considered

1. **One `openshift-environment` module, hub baked in, clusters via a
   map** (chosen). The module takes the environment name, the hub's
   config, and a `clusters` map of zero or more hub-managed clusters.
   Internally, the hub and every cluster resolve to calls of a shared
   internal submodule that creates DNS + cert-manager policy + the
   `openshift-oidc` bundle, parameterized by role. Root usage is one
   module block per environment, and adding a cluster is adding one map
   entry.
2. **Separate `openshift-environment` (hub-only) and `openshift-cluster`
   (spoke-only) modules**, with the environment's zone outputs wired
   manually into one `openshift-cluster` block per cluster at the root.
   Rejected: every cluster becomes its own module block with manually
   passed zone outputs, which is the boilerplate this design is meant to
   remove, and doesn't give "add a cluster" as a single map edit.
3. **A single `openshift-cluster` module usable standalone**, where the
   first "hub" instance for an environment creates the zone and later
   "spoke" instances reference it by data lookup. Rejected: ambiguous
   zone ownership (nothing stops two instances both claiming to create
   it), and no single place to hold environment-wide invariants (like the
   hosted/standalone-needs-hub-HCP validation below).

## Design

### Module layout

```
modules/
  openshift-environment/   # public: one instance per environment
  openshift-cluster/       # internal: called by openshift-environment, for_each over hub + clusters
```

`openshift-cluster` is still a regular module (not a Terraform "nested
module" trick) so it can be read, tested, and reused on its own later if
a second composition is ever needed — but it is not meant to be called
directly from the root today.

### Roles

Every entry (the hub, and each cluster) has a `role`:

| Role         | Meaning                                                                        |
| ------------ | ------------------------------------------------------------------------------ |
| `hub`        | Runs ACM and, optionally, HyperShift control planes for this environment's `hosted` clusters |
| `hosted`     | A HyperShift-hosted cluster whose control plane runs on the hub; its own oauth/konnectivity/ignition names resolve via the hub's `*.hcp`/`*.hcp-int` wildcards |
| `standalone` | A separate cluster in this environment that makes no use of the hub's ingress  |

Validation: an environment cannot declare a `hosted` cluster unless its
`hub` has both `hcp_ip` and `hcp_int_ip` set (that's what gives the
`hosted` cluster's service names somewhere to resolve to). Enforced with a
`check` block in `openshift-environment`.

### `openshift-environment` variables

```hcl
variable "name" {
  description = "Environment slug. The hosted zone is \"<name>.massopen.cloud\"."
  type        = string
}

variable "oidc_bucket_domain_name" {
  description = "Regional domain name of the shared OIDC discovery S3 bucket (root passes aws_s3_bucket.oac_oidc)."
  type        = string
}

variable "parent_zone_id" {
  description = "Zone ID of the massopen.cloud hosted zone, for the delegation NS record (root passes aws_route53_zone.this[\"massopen.cloud\"].zone_id)."
  type        = string
}

variable "hub" {
  description = "The environment's hub cluster."
  type = object({
    api_ip     = string
    apps_ip    = string
    api_int_ip = optional(string) # defaults to api_ip
    s3_ip      = optional(string) # omit if the hub runs no object-storage proxy
    hcp_ip     = optional(string) # set only if the hub offers HyperShift control planes
    hcp_int_ip = optional(string)

    eso_readable_secret_prefixes = optional(list(string), [])
    eso_writable_secret_prefixes = optional(list(string), [])
    service_account_roles = optional(map(object({
      namespace       = string
      service_account = string
      policy_arns     = list(string)
    })), {})
  })
}

variable "clusters" {
  description = "Clusters this environment's hub manages, keyed by cluster name."
  type = map(object({
    role       = string # "hosted" or "standalone"
    api_ip     = string
    apps_ip    = string
    api_int_ip = optional(string) # defaults to api_ip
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

### What `openshift-environment` creates directly

- `aws_route53_zone.this` — the one hosted zone, `"${var.name}.massopen.cloud"`.
  No check against existing legacy zone names (e.g. `se.massopen.cloud`,
  already declared by hand in `hosted-zones.tf`): a same-named zone is a
  real footgun AWS won't stop, but this repo is small and every change is
  reviewed, so it's left to PR review rather than a hard-coded denylist in
  the module.
- A `local.cluster_defaults` object providing every optional key
  (`s3_ip = null`, `hcp_ip = null`, `hcp_int_ip = null`,
  `eso_readable_secret_prefixes = []`, etc.) at its default value, same
  shape and purpose as today's `openshift_oidc_cluster_defaults` in
  `main.tf`. Both the hub entry and every entry in `var.clusters` are
  built with `merge(local.cluster_defaults, { ... })`, so every entry in
  the resulting map has an identical key set — including the hub-only
  `hcp_ip`/`hcp_int_ip` keys, which are simply `null` on every `hosted`/
  `standalone` entry. This is what avoids the "differing key sets get
  unified and backfilled as known-after-apply" trap the Constraints
  section calls out.
- `local.cluster_instances` — `merge({ hub = merge(local.cluster_defaults, var.hub, { role = "hub" }) }, { for k, v in var.clusters : k => merge(local.cluster_defaults, v) })`,
  with `api_int_ip` further normalized to `coalesce(v.api_int_ip, v.api_ip)`
  on every entry so the submodule always receives an explicit value.
- `module.cluster` — `for_each = local.cluster_instances`, calling
  `./modules/openshift-cluster`, passing the zone id/arn, the
  environment name, and each entry's fields.
- `aws_route53_record.delegation` — a single `NS` record named
  `"${var.name}.massopen.cloud"` in `var.parent_zone_id`, with
  `records = [for ns in aws_route53_zone.this.name_servers : "${ns}."]`.
  Same shape as the existing delegation records in `hosted-zones.tf`
  (e.g. `se_prod_hub_delegation`), just generated instead of hand-written.

### What `openshift-cluster` creates, per instance

Given `environment_name`, `zone_id`, `zone_arn`, `cluster_name` (the map
key — `"hub"` or the cluster's own name), `role`, and the IP/secret-prefix
fields above:

- `dns_label = cluster_name == "hub" ? "hub.${environment_name}" : "${cluster_name}.${environment_name}"`
- Route53 records, all in the one zone:
  - `aws_route53_record.api` → `api.${dns_label}.massopen.cloud`
  - `aws_route53_record.api_int` → `api-int.${dns_label}.massopen.cloud`,
    created unconditionally for every role, including `standalone`. The
    ADR's own two sections disagree on whether a spoke needs this (the
    "what do we need" table says hub-only; the "spoke clusters" section
    lists it as a resulting record), but since this module manages no
    `external-dns` for any cluster under it (a non-goal above), there's
    no other actor that could ever write this record, so there's no
    static-vs-dynamic conflict to worry about from always creating it.
  - `aws_route53_record.apps_wildcard` → `*.apps.${dns_label}.massopen.cloud`
  - `aws_route53_record.s3` (`count = var.s3_ip == null ? 0 : 1`) → `s3.${dns_label}.massopen.cloud`
  - `aws_route53_record.hcp_wildcard` / `hcp_int_wildcard` (`count = role == "hub" && var.hcp_ip != null ? 1 : 0`, same for `hcp_int_ip`) → `*.hcp.${dns_label}.massopen.cloud` / `*.hcp-int.${dns_label}.massopen.cloud`
- `module.cert_manager_policy` (`./modules/iam-policy/cert-manager-route53`):
  `zone_arn = var.zone_arn`, `cluster_subdomain = "${dns_label}.massopen.cloud"`.
  No `additional_zone_names` needed — unlike the legacy layout, a hub's
  HCP wildcards live in the same zone, not a delegated sub-zone.
- `module.openshift_oidc` (`./modules/openshift-oidc`):
  `cluster_name = dns_label`, `cert_manager_policy_arn` from the policy
  module above, `oidc_bucket_domain_name` passed through, and the
  `eso_readable_secret_prefixes`/`eso_writable_secret_prefixes`/
  `service_account_roles` passed through unchanged.

This means a cluster's identity (OIDC issuer path, Secrets Manager prefix,
IAM role names) is `hub.<environment>` or `<cluster>.<environment>` — the
same string as its DNS name. That's new (today's flat names like
`se-prod-hub` don't match this), but since this module only targets
brand-new environments there's no existing OIDC provider to preserve.

### Outputs

- `zone_id`, `zone_arn`, `zone_name`, `name_servers` — exposed for
  visibility/debugging. Delegation into the parent zone is no longer a
  manual step done with these (see `aws_route53_record.delegation`
  above), but they're useful to have on hand regardless.
- `cluster_oidc_role_arns` — map of cluster name to `{ eso_role_arn,
  cert_manager_role_arn }`, passed through from each `openshift_oidc`
  instance, in case a future resource needs to reference them. Keyed by
  the same key used in `var.clusters` (plus `"hub"`) — i.e. `"workload0"`,
  not the derived `dns_label` (`"workload0.se-dev"`) — since that's the
  key callers already have in hand from the input they wrote.

### Root usage example

```hcl
module "se_dev" {
  source                  = "./modules/openshift-environment"
  name                     = "se-dev"
  oidc_bucket_domain_name = aws_s3_bucket.oac_oidc.bucket_regional_domain_name
  parent_zone_id          = aws_route53_zone.this["massopen.cloud"].zone_id

  hub = {
    api_ip  = "10.20.x.x"
    apps_ip = "10.20.x.x"
  }

  clusters = {
    workload0 = {
      role    = "hosted"
      api_ip  = "10.20.x.x"
      apps_ip = "10.20.x.x"
    }
  }
}
```

## What's left to the builder

- Exact resource/local names inside `openshift-cluster` (the sketch above
  names them; minor renames for Terraform style are fine).
- Whether `check` block validation (role `hosted` requires hub HCP IPs) is
  expressed as a `check` block or a `precondition` — whichever reads more
  naturally once written; either satisfies the requirement.
- `REFERENCE.md`/`terraform-docs` regeneration after the modules land —
  same process already used for every other module in this repo.
- Unit/plan-level testing approach: this repo has no existing Terraform
  test suite to match; a reasonable minimum is `tofu validate` plus a
  `tofu plan` against a throwaway `se-dev` instance before merging.
