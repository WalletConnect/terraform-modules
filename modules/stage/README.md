# `stage` module

Module to extract the name of the current stage from the name of the current Terraform workspace.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.0 |

## Providers

No providers.

## Modules

No modules.

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_delimiter"></a> [delimiter](#input\_delimiter) | Delimiter to be used between ID elements | `string` | `"-"` | no |
| <a name="input_namespace"></a> [namespace](#input\_namespace) | The namespace prefix | `string` | `"wl"` | no |
| <a name="input_project"></a> [project](#input\_project) | The name of the project. | `string` | n/a | yes |
| <a name="input_stage_dev"></a> [stage\_dev](#input\_stage\_dev) | The name of the development stage, used to determine the value of the `dev` output. | `string` | `"dev"` | no |
| <a name="input_stage_prod"></a> [stage\_prod](#input\_stage\_prod) | The name of the production stage, used to determine the value of the `prod` output. | `string` | `"prod"` | no |
| <a name="input_stage_staging"></a> [stage\_staging](#input\_stage\_staging) | The name of the staging stage, used to determine the value of the `staging` output. | `string` | `"staging"` | no |
| <a name="input_stages"></a> [stages](#input\_stages) | The list of stages to check. | `list(string)` | <pre>[<br>  "dev",<br>  "staging",<br>  "prod"<br>]</pre> | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_dev"></a> [dev](#output\_dev) | True if the stage is `dev` |
| <a name="output_prod"></a> [prod](#output\_prod) | True if the stage is `prod` |
| <a name="output_stage"></a> [stage](#output\_stage) | The name of the current stage |
| <a name="output_staging"></a> [staging](#output\_staging) | True if the stage is `staging` |
<!-- END_TF_DOCS -->
