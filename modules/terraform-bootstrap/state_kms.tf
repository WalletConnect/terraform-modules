locals {
  state_key_use = [
    "kms:Decrypt",
    "kms:Encrypt",
    "kms:GenerateDataKey*",
    "kms:ReEncrypt*",
  ]
  state_key_admin = [
    "kms:CreateGrant",
    # Repointing an alias to another key would make tools that encrypt by alias
    # (SOPS rules, scripts) use a key outside this allowlist.
    "kms:DeleteAlias",
    "kms:DisableKey",
    "kms:DisableKeyRotation",
    "kms:PutKeyPolicy",
    # A replica gets its own key policy, so making one could bypass this allowlist.
    "kms:ReplicateKey",
    "kms:ScheduleKeyDeletion",
    "kms:UpdateAlias",
    "kms:UpdatePrimaryRegion",
  ]
}

# Same allowlist as the bucket: without the key, the state objects are unreadable
# even if the bucket policy is reset.
data "aws_iam_policy_document" "state_key" {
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
    actions   = local.state_key_use
    resources = ["*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnNotLike"
      variable = "aws:PrincipalArn"
      values   = concat([local.repo_runner_role_arns, local.sso_role_arns, local.root_arn], local.admin_role_arns)
    }
  }

  statement {
    sid       = "DenyOtherSsoUsers"
    effect    = "Deny"
    actions   = concat(local.state_key_use, local.state_key_admin)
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

  # Read-Only SSO has no kms:Decrypt: lets the allowlisted people read state with it.
  statement {
    sid       = "AllowPeopleToDecrypt"
    actions   = ["kms:Decrypt", "kms:DescribeKey"]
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
      values   = local.state_admin_userids
    }
  }
}

# Multi-region so a replica can be added later (disaster recovery) without a new key
# and re-encryption. No replica is created here.
resource "aws_kms_key" "state" {
  description             = "Terraform state in ${var.bucket_name} (terraform-bootstrap)"
  enable_key_rotation     = true
  multi_region            = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.state_key.json

  lifecycle {
    precondition {
      condition     = alltrue([for arn in var.admin_role_arns : split(":", arn)[4] == local.account_id])
      error_message = "admin_role_arns must be roles in the account this module runs in."
    }
  }
}

resource "aws_kms_alias" "state" {
  name          = "alias/terraform-state-${var.github_repo}"
  target_key_id = aws_kms_key.state.key_id
}
