output "state_bucket" {
  description = "State bucket name."
  value       = aws_s3_bucket.state.id
}

output "state_key_arn" {
  description = "KMS key encrypting the state bucket."
  value       = aws_kms_key.state.arn
}

output "secrets_key_arn" {
  description = "KMS key for this repo's SOPS secrets file. Put it in .sops.yaml. Null when create_secrets_key is false."
  value       = one(aws_kms_key.secrets[*].arn)
}

output "role_arns" {
  description = "Runner role ARNs, by name."
  value       = { for name, role in aws_iam_role.terraform : name => role.arn }
}
