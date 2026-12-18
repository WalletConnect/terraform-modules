# WalletConnect Terraform Modules

This repository holds all modules to be shared between multiple projects

## Modules moved from the HCP Terraform private registry

Copied unchanged from their single-module repos, at the version the registry served.
Each is tagged `<module>/v<version>`, so a caller swaps only its `source` and drops `version`:

| Registry source (old) | Source here |
|---|---|
| `app.terraform.io/wallet-connect/label/null` 0.3.2 | `github.com/WalletConnect/terraform-modules//modules/label?ref=label/v0.3.2` |
| `app.terraform.io/wallet-connect/stage/null` 0.1.0 | `github.com/WalletConnect/terraform-modules//modules/stage?ref=stage/v0.1.0` |
| `app.terraform.io/wallet-connect/ecs_cpu_mem/aws` 1.0.0 | `github.com/WalletConnect/terraform-modules//modules/ecs_cpu_mem?ref=ecs_cpu_mem/v1.0.0` |

`stage` derives the stage from `terraform.workspace`. Under the S3 backend every root runs in the
`default` workspace, so a root leaving HCP Terraform should pass its stage as a variable instead.
