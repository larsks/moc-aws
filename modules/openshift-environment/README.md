<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_cluster"></a> [cluster](#module\_cluster) | ../openshift-cluster | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [aws_route53_record.delegation](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_zone.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_zone) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_hub"></a> [hub](#input\_hub) | The environment's hub cluster. | <pre>object({<br/>    api_ip     = string<br/>    apps_ip    = string<br/>    api_int_ip = optional(string)<br/>    s3_ip      = optional(string)<br/>    hcp_ip     = optional(string)<br/>    hcp_int_ip = optional(string)<br/><br/>    eso_readable_secret_prefixes = optional(list(string), [])<br/>    eso_writable_secret_prefixes = optional(list(string), [])<br/>    service_account_roles = optional(map(object({<br/>      namespace       = string<br/>      service_account = string<br/>      policy_arns     = list(string)<br/>    })), {})<br/>  })</pre> | n/a | yes |
| <a name="input_name"></a> [name](#input\_name) | Environment slug. The hosted zone is "<name>.massopen.cloud". | `string` | n/a | yes |
| <a name="input_oidc_bucket_domain_name"></a> [oidc\_bucket\_domain\_name](#input\_oidc\_bucket\_domain\_name) | Regional domain name of the shared OIDC discovery S3 bucket. | `string` | n/a | yes |
| <a name="input_parent_zone_id"></a> [parent\_zone\_id](#input\_parent\_zone\_id) | Zone ID of the massopen.cloud hosted zone, for the delegation NS record. | `string` | n/a | yes |
| <a name="input_clusters"></a> [clusters](#input\_clusters) | Clusters this environment's hub manages, keyed by cluster name. | <pre>map(object({<br/>    role       = string<br/>    api_ip     = string<br/>    apps_ip    = string<br/>    api_int_ip = optional(string)<br/>    s3_ip      = optional(string)<br/><br/>    eso_readable_secret_prefixes = optional(list(string), [])<br/>    eso_writable_secret_prefixes = optional(list(string), [])<br/>    service_account_roles = optional(map(object({<br/>      namespace       = string<br/>      service_account = string<br/>      policy_arns     = list(string)<br/>    })), {})<br/>  }))</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_oidc_role_arns"></a> [cluster\_oidc\_role\_arns](#output\_cluster\_oidc\_role\_arns) | Map of cluster name ("hub" plus every key in var.clusters) to its ESO and cert-manager role ARNs. |
| <a name="output_name_servers"></a> [name\_servers](#output\_name\_servers) | n/a |
| <a name="output_zone_arn"></a> [zone\_arn](#output\_zone\_arn) | n/a |
| <a name="output_zone_id"></a> [zone\_id](#output\_zone\_id) | n/a |
| <a name="output_zone_name"></a> [zone\_name](#output\_zone\_name) | n/a |
<!-- END_TF_DOCS -->
