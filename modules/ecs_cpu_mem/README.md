# ECS Fargate CPU/Memory calculator

Tries to calculate the closest valid upper bound CPU and Memory for an ECS Fargate task definition.

<!-- BEGINNING OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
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
| <a name="input_cpu"></a> [cpu](#input\_cpu) | The number of CPU cores | `number` | n/a | yes |
| <a name="input_memory"></a> [memory](#input\_memory) | The amount of memory in MB | `number` | n/a | yes |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_cpu"></a> [cpu](#output\_cpu) | The closest valid upper bound for number of CPUs. |
| <a name="output_memory"></a> [memory](#output\_memory) | The closest valid upper bound for amount of memory in MB. |
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
