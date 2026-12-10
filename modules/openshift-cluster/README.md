<!-- BEGIN_TF_DOCS -->
## Requirements

No requirements.

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_cert_manager_policy"></a> [cert\_manager\_policy](#module\_cert\_manager\_policy) | ../iam-policy/cert-manager-route53 | n/a |
| <a name="module_openshift_oidc"></a> [openshift\_oidc](#module\_openshift\_oidc) | ../openshift-oidc | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_route53_record.api](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.api_int](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.apps_wildcard](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.hcp_int_wildcard](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.hcp_wildcard](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.s3](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_int_ip"></a> [api\_int\_ip](#input\_api\_int\_ip) | Internal API VIP. Callers should pass api\_ip here when no separate internal address exists. | `string` | n/a | yes |
| <a name="input_api_ip"></a> [api\_ip](#input\_api\_ip) | External API VIP. | `string` | n/a | yes |
| <a name="input_apps_ip"></a> [apps\_ip](#input\_apps\_ip) | Default ingress wildcard VIP. | `string` | n/a | yes |
| <a name="input_cluster_name"></a> [cluster\_name](#input\_cluster\_name) | This cluster's name within the environment. Use "hub" for the environment's hub cluster. | `string` | n/a | yes |
| <a name="input_environment_name"></a> [environment\_name](#input\_environment\_name) | The environment this cluster belongs to (e.g. "se-dev"). Used to derive the cluster's DNS label. | `string` | n/a | yes |
| <a name="input_oidc_bucket_domain_name"></a> [oidc\_bucket\_domain\_name](#input\_oidc\_bucket\_domain\_name) | Regional domain name of the shared S3 bucket hosting OIDC discovery documents. | `string` | n/a | yes |
| <a name="input_role"></a> [role](#input\_role) | One of "hub", "hosted", "standalone". | `string` | n/a | yes |
| <a name="input_zone_arn"></a> [zone\_arn](#input\_zone\_arn) | ARN of the environment's hosted zone, passed through to the cert-manager policy module. | `string` | n/a | yes |
| <a name="input_zone_id"></a> [zone\_id](#input\_zone\_id) | Zone ID of the environment's hosted zone, where this cluster's Route53 records are created. | `string` | n/a | yes |
| <a name="input_eso_readable_secret_prefixes"></a> [eso\_readable\_secret\_prefixes](#input\_eso\_readable\_secret\_prefixes) | List of additional Secrets Manager name prefixes that ESO is allowed to read. | `list(string)` | `[]` | no |
| <a name="input_eso_writable_secret_prefixes"></a> [eso\_writable\_secret\_prefixes](#input\_eso\_writable\_secret\_prefixes) | List of Secrets Manager name prefixes that ESO is allowed to create. | `list(string)` | `[]` | no |
| <a name="input_hcp_int_ip"></a> [hcp\_int\_ip](#input\_hcp\_int\_ip) | HyperShift hosted-cluster ingress internal wildcard VIP. Only meaningful when role = "hub". | `string` | `null` | no |
| <a name="input_hcp_ip"></a> [hcp\_ip](#input\_hcp\_ip) | HyperShift hosted-cluster ingress external wildcard VIP. Only meaningful when role = "hub". | `string` | `null` | no |
| <a name="input_s3_ip"></a> [s3\_ip](#input\_s3\_ip) | Object-storage proxy VIP. Omit (null) if this cluster runs no object-storage proxy. | `string` | `null` | no |
| <a name="input_service_account_roles"></a> [service\_account\_roles](#input\_service\_account\_roles) | Map of arbitrary Kubernetes service accounts to IAM roles. | <pre>map(object({<br/>    namespace       = string<br/>    service_account = string<br/>    policy_arns     = list(string)<br/>  }))</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cert_manager_role_arn"></a> [cert\_manager\_role\_arn](#output\_cert\_manager\_role\_arn) | ARN of this cluster's cert-manager IAM role. |
| <a name="output_dns_label"></a> [dns\_label](#output\_dns\_label) | The derived DNS label (e.g. "hub.se-dev" or "workload0.se-dev"), used as this cluster's identity elsewhere (OIDC issuer path, Secrets Manager prefix). |
| <a name="output_eso_role_arn"></a> [eso\_role\_arn](#output\_eso\_role\_arn) | ARN of this cluster's ESO IAM role. |
| <a name="output_oidc_issuer_url"></a> [oidc\_issuer\_url](#output\_oidc\_issuer\_url) | This cluster's OIDC issuer URL (the S3 path used as its serviceAccountIssuer). |
| <a name="output_secret_arn"></a> [secret\_arn](#output\_secret\_arn) | ARN of the Secrets Manager secret containing this cluster's OIDC configuration. |
| <a name="output_service_account_role_arns"></a> [service\_account\_role\_arns](#output\_service\_account\_role\_arns) | Map of this cluster's service\_account\_roles keys to the ARN of the IAM role created for each. |
<!-- END_TF_DOCS -->