# Roles are created by hand at genesis and imported, or created by an apply under an
# admin role (README.md).
# The GitHub OIDC provider is shared with other roles: read, not managed.
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_iam_openid_connect_provider" "tfc" {
  count = local.tfc_trusted ? 1 : 0
  url   = "https://${var.tfc_hostname}"
}

data "aws_iam_policy_document" "trust" {
  for_each = local.roles

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = each.value.subjects
    }
  }

  dynamic "statement" {
    for_each = length(each.value.tfc_subjects) > 0 ? [each.value.tfc_subjects] : []

    content {
      actions = ["sts:AssumeRoleWithWebIdentity"]

      principals {
        type        = "Federated"
        identifiers = [data.aws_iam_openid_connect_provider.tfc[0].arn]
      }

      condition {
        test     = "StringEquals"
        variable = "${var.tfc_hostname}:aud"
        values   = [var.tfc_audience]
      }

      # StringLike: a subject may name its project as "*".
      condition {
        test     = "StringLike"
        variable = "${var.tfc_hostname}:sub"
        values   = statement.value
      }
    }
  }
}

resource "aws_iam_role" "terraform" {
  for_each = local.roles

  name                 = each.key
  description          = "${var.github_org}/${var.github_repo} Terraform, GitHub Actions${length(each.value.tfc_subjects) > 0 ? " and HCP Terraform" : ""} OIDC (terraform-bootstrap)"
  assume_role_policy   = data.aws_iam_policy_document.trust[each.key].json
  max_session_duration = each.value.max_session_duration
}

resource "aws_iam_role_policy_attachment" "terraform" {
  for_each = local.roles

  role       = aws_iam_role.terraform[each.key].name
  policy_arn = each.value.managed_policy
}

data "aws_iam_policy_document" "state_access" {
  for_each = local.roles

  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }

  statement {
    sid       = "ReadState"
    actions   = ["s3:GetObject"]
    resources = [for object in each.value.objects : "${aws_s3_bucket.state.arn}/${object}"]
  }

  # Plan roles write only the lock files.
  statement {
    sid     = "WriteState"
    actions = ["s3:PutObject", "s3:DeleteObject"]
    resources = [
      for object in(each.value.read_only ? each.value.locks : each.value.objects) :
      "${aws_s3_bucket.state.arn}/${object}"
    ]
  }

  statement {
    sid       = "UseStateKey"
    actions   = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKey"]
    resources = [aws_kms_key.state.arn]
  }

  dynamic "statement" {
    for_each = aws_kms_key.secrets

    content {
      sid       = "DecryptTerraformSecrets"
      actions   = ["kms:Decrypt"]
      resources = [statement.value.arn]
    }
  }

  # Reads a plan needs that ReadOnlyAccess does not grant. Add here, not per repo.
  dynamic "statement" {
    for_each = each.value.read_only ? [1] : []

    content {
      sid     = "ReadOnlyAccessGaps"
      actions = ["oam:ListTagsForResource"]
      resources = [
        "arn:aws:oam:*:${local.account_id}:link/*",
        "arn:aws:oam:*:${local.account_id}:sink/*",
      ]
    }
  }

  dynamic "statement" {
    for_each = each.value.extra_statements

    content {
      sid       = statement.value.sid
      actions   = statement.value.actions
      resources = statement.value.resources
    }
  }
}

resource "aws_iam_role_policy" "state_access" {
  for_each = local.roles

  name   = "terraform-state"
  role   = aws_iam_role.terraform[each.key].name
  policy = data.aws_iam_policy_document.state_access[each.key].json
}

# Stops a CI run from widening its own access: no edits to any terraform-* role,
# and no taking over an Identity Center role (whose session names the policies trust).
# Does not stop another human admin: see README.md, "Limits".
data "aws_iam_policy_document" "guard" {
  statement {
    sid    = "DenyEditingProtectedRoles"
    effect = "Deny"
    actions = [
      "iam:AttachRolePolicy",
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:DeleteRolePermissionsBoundary",
      "iam:DeleteRolePolicy",
      "iam:DetachRolePolicy",
      "iam:PutRolePermissionsBoundary",
      "iam:PutRolePolicy",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:UpdateAssumeRolePolicy",
      "iam:UpdateRole",
      "iam:UpdateRoleDescription",
    ]
    resources = [
      local.runner_role_arns,
      "arn:aws:iam::${local.account_id}:role/aws-reserved/*",
    ]
  }

  statement {
    sid       = "DenyAssumingSsoRoles"
    effect    = "Deny"
    actions   = ["sts:AssumeRole", "sts:SetSourceIdentity", "sts:TagSession"]
    resources = ["arn:aws:iam::${local.account_id}:role/aws-reserved/*"]
  }

  # The bucket and key policies are the only thing between CI and everyone's state.
  statement {
    sid       = "DenyKeyPolicyChanges"
    effect    = "Deny"
    actions   = ["kms:PutKeyPolicy", "kms:ScheduleKeyDeletion", "kms:DisableKey", "kms:CreateGrant", "kms:ReplicateKey", "kms:UpdatePrimaryRegion", "kms:UpdateAlias", "kms:DeleteAlias"]
    resources = concat([aws_kms_key.state.arn], aws_kms_key.secrets[*].arn)
  }
}

resource "aws_iam_role_policy" "guard" {
  for_each = local.roles

  name   = "terraform-guard"
  role   = aws_iam_role.terraform[each.key].name
  policy = data.aws_iam_policy_document.guard.json
}
