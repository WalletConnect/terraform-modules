locals {
  secrets_key_use     = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey*", "kms:ReEncrypt*"]
  secrets_key_encrypt = ["kms:Encrypt", "kms:GenerateDataKey*", "kms:ReEncrypt*"]
}

# Encrypts this repo's Terraform secrets file (SOPS). People and admin roles encrypt
# and decrypt, runner roles only decrypt, and only state admins and admin roles can
# change the key.
data "aws_iam_policy_document" "secrets_key" {
  count = var.create_secrets_key ? 1 : 0

  # Standard root statement: IAM policies apply and the key can never be orphaned.
  statement {
    sid       = "EnableIamPolicies"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = [local.root_arn]
    }
  }

  statement {
    sid       = "DenyUseOutsideAllowlist"
    effect    = "Deny"
    actions   = local.secrets_key_use
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnNotLike"
      variable = "aws:PrincipalArn"
      values   = concat(local.role_arns, [local.sso_role_arns, local.root_arn], local.admin_role_arns)
    }
  }

  statement {
    sid       = "DenyOtherSsoUsers"
    effect    = "Deny"
    actions   = concat(local.secrets_key_use, local.state_key_admin)
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:PrincipalArn"
      values   = [local.sso_role_arns]
    }

    condition {
      test     = "StringNotLike"
      variable = "aws:userid"
      values   = local.secret_users_userids
    }
  }

  # Runner roles never administer the key.
  statement {
    sid       = "DenyKeyAdminExceptPeople"
    effect    = "Deny"
    actions   = local.state_key_admin
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnNotLike"
      variable = "aws:PrincipalArn"
      values   = concat([local.sso_role_arns, local.root_arn], local.admin_role_arns)
    }
  }

  statement {
    sid       = "DenyKeyAdminForRepoAdmins"
    effect    = "Deny"
    actions   = local.state_key_admin
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:PrincipalArn"
      values   = [local.sso_role_arns]
    }

    condition {
      test     = "StringNotLike"
      variable = "aws:userid"
      values   = local.state_admin_userids
    }
  }

  statement {
    sid       = "DenyRunnerEncrypt"
    effect    = "Deny"
    actions   = local.secrets_key_encrypt
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:PrincipalArn"
      values   = local.role_arns
    }
  }

  # Read-Only SSO has no KMS use: lets the listed people edit the secrets file with it.
  statement {
    sid       = "AllowPeopleToUse"
    actions   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey*", "kms:DescribeKey"]
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalAccount"
      values   = [local.account_id]
    }

    condition {
      test     = "ArnLike"
      variable = "aws:PrincipalArn"
      values   = [local.sso_role_arns]
    }

    condition {
      test     = "StringLike"
      variable = "aws:userid"
      values   = local.secret_users_userids
    }
  }
}

# Multi-region, like the state key.
resource "aws_kms_key" "secrets" {
  count = var.create_secrets_key ? 1 : 0

  description             = "Terraform secrets (SOPS) of ${var.github_org}/${var.github_repo} (terraform-bootstrap)"
  enable_key_rotation     = true
  multi_region            = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.secrets_key[0].json
}

resource "aws_kms_alias" "secrets" {
  count = var.create_secrets_key ? 1 : 0

  name          = "alias/terraform-secrets-${var.github_repo}"
  target_key_id = aws_kms_key.secrets[0].key_id
}
