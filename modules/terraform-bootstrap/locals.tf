data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  root_arn   = "arn:aws:iam::${local.account_id}:root"

  # IAM Identity Center roles. Customers cannot create roles under /aws-reserved/.
  sso_role_arns = "arn:aws:iam::${local.account_id}:role/aws-reserved/sso.amazonaws.com/*"

  # Every runner role in the account, any repo. The guard policy stops CI from
  # creating or editing roles with this prefix.
  runner_role_arns = "arn:aws:iam::${local.account_id}:role/terraform-*"

  # This repo's runner roles: the only roles allowed into its bucket and keys.
  repo_runner_role_arns = "arn:aws:iam::${local.account_id}:role/terraform-${var.github_repo}-*"

  admin_role_arns = var.admin_role_arns

  state_admin_userids  = [for user in var.state_admins : "*:${user}"]
  secret_users         = distinct(concat(var.state_admins, var.repo_admins))
  secret_users_userids = [for user in local.secret_users : "*:${user}"]

  subject_prefix = coalesce(var.oidc_subject_prefix, "repo:${var.github_org}/${var.github_repo}")

  roles = {
    for key, role in var.roles : "terraform-${var.github_repo}-${key}" => merge(role, {
      subjects = [for subject in role.subjects : "${local.subject_prefix}:${subject}"]
      objects  = role.state_paths
      locks    = [for path in role.state_paths : "${path}.tflock"]
    })
  }
  tfc_trusted = anytrue([for role in var.roles : length(role.tfc_subjects) > 0])
  role_arns   = [for name in keys(local.roles) : "arn:aws:iam::${local.account_id}:role/${name}"]
}
