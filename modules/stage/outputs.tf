output "stage" {
  value       = local.stage
  description = "The name of the current stage"
}

output "dev" {
  value       = local.stage == var.stage_dev
  description = "True if the stage is `dev`"
}

output "staging" {
  value       = local.stage == var.stage_staging
  description = "True if the stage is `staging`"
}

output "prod" {
  value       = local.stage == var.stage_prod
  description = "True if the stage is `prod`"
}
