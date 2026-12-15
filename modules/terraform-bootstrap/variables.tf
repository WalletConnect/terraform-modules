variable "github_org" {
  description = "GitHub organization, exactly as on GitHub (e.g. my-org). First path segment after terraform/."
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name, exactly as on GitHub (e.g. my-service)."
  type        = string
}

variable "bucket_name" {
  description = "State bucket of this repo in this AWS account. S3 names are global, so include the environment."
  type        = string
}

variable "state_admins" {
  description = "Identity Center usernames (SSO session names) allowed to read state and to use and administer both KMS keys."
  type        = list(string)

  validation {
    condition     = length(var.state_admins) > 0
    error_message = "At least one state admin is required, or nobody but the root user can recover the bucket."
  }
}

variable "admin_role_arns" {
  description = "ARNs of IAM roles in this account that manage the bucket and keys like the state admins: state objects, use of both keys, and changes to the bucket and key policies. For a pipeline that applies this module, e.g. HCP Terraform's run role. Whoever can assume these roles gets the same access."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for arn in var.admin_role_arns : can(regex("^arn:aws:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "admin_role_arns are IAM role ARNs without wildcards, e.g. arn:aws:iam::123456789012:role/TerraformCloud."
  }

  # A runner role as admin would let CI change the policies that confine it.
  validation {
    condition     = alltrue([for arn in var.admin_role_arns : !can(regex(":role/(.+/)?terraform-[^/]+$", arn))])
    error_message = "admin_role_arns must not be runner roles (terraform-*)."
  }
}

variable "create_secrets_key" {
  description = "Create the KMS key for this repo's SOPS secrets file, its alias, and the runner roles' decrypt grant. False for a repo whose SOPS key is managed elsewhere: grant its runner roles decrypt with extra_statements."
  type        = bool
  default     = true
}

variable "repo_admins" {
  description = "Identity Center usernames allowed to encrypt and decrypt this repo's Terraform secrets (SOPS). They get no state access."
  type        = list(string)
  default     = []

  validation {
    condition     = var.create_secrets_key || length(var.repo_admins) == 0
    error_message = "repo_admins only apply to the secrets key: leave it empty when create_secrets_key is false."
  }
}

variable "oidc_subject_prefix" {
  description = "GitHub OIDC subject prefix. Defaults to repo:<org>/<repo>. Repos with an immutable subject use e.g. repo:<org>@<org id>/<repo>@<repo id>."
  type        = string
  default     = null
}

variable "roles" {
  description = <<-EOT
    Runner roles, keyed by suffix: the role is named terraform-<repo>-<key>.
    - subjects: OIDC subject suffixes after the prefix, e.g. ["pull_request", "environment:staging"].
    - managed_policy: AWS managed policy ARN attached to the role.
    - max_session_duration: seconds.
    - state_paths: object keys in the bucket the role reads and writes, globs allowed, e.g. ["*"] or ["terraform/<org>/<repo>/*/dev-pool-*"]. The caller decides the key layout. Plan roles write only "<path>.tflock".
    - read_only: true for plan roles. They write only the lock files.
    - extra_statements: additional identity policy statements (e.g. decrypting an app SOPS key).
    - tfc_subjects: HCP Terraform dynamic credential subjects that may also assume the role,
      "organization:<org>:project:<project>:workspace:<workspace>:run_phase:<plan|apply>". Roles that
      are not read_only take only run_phase:apply: speculative plans run unreviewed code.
  EOT
  type = map(object({
    subjects             = list(string)
    managed_policy       = string
    max_session_duration = optional(number, 3600)
    state_paths          = list(string)
    read_only            = optional(bool, false)
    tfc_subjects         = optional(list(string), [])
    extra_statements = optional(list(object({
      sid       = string
      actions   = list(string)
      resources = list(string)
    })), [])
  }))

  validation {
    condition     = alltrue([for key in keys(var.roles) : can(regex("^[a-z0-9-]+$", key))])
    error_message = "Role keys must be lowercase letters, digits and hyphens."
  }

  validation {
    condition = alltrue(flatten([
      for role in values(var.roles) : [
        for subject in role.tfc_subjects :
        can(regex("^organization:[^:*]+:project:[^:]+:workspace:[^:*]+:run_phase:(plan|apply)$", subject))
      ]
    ]))
    error_message = "tfc_subjects must be organization:<org>:project:<project>:workspace:<workspace>:run_phase:<plan|apply>, with no wildcard in the organization or workspace."
  }

  validation {
    condition = alltrue(flatten([
      for role in values(var.roles) : [
        for subject in role.tfc_subjects : role.read_only || endswith(subject, ":run_phase:apply")
      ]
    ]))
    error_message = "Only read_only roles may trust run_phase:plan: speculative plans run unreviewed code."
  }
}

variable "tfc_hostname" {
  description = "HCP Terraform (or Terraform Enterprise) host of the OIDC provider that tfc_subjects refer to. The provider must exist in the account."
  type        = string
  default     = "app.terraform.io"
}

variable "tfc_audience" {
  description = "Audience of the HCP Terraform workload identity tokens (TFC_AWS_WORKLOAD_IDENTITY_AUDIENCE)."
  type        = string
  default     = "aws.workload.identity"
}

variable "protected_paths" {
  description = "Object keys no runner role may write or delete, globs allowed. Typically the key of the root that calls this module, which holds the bucket and key policies."
  type        = list(string)
  default     = []
}
