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

variable "repo_admins" {
  description = "Identity Center usernames allowed to encrypt and decrypt this repo's Terraform secrets (SOPS). They get no state access."
  type        = list(string)
  default     = []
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
  EOT
  type = map(object({
    subjects             = list(string)
    managed_policy       = string
    max_session_duration = optional(number, 3600)
    state_paths          = list(string)
    read_only            = optional(bool, false)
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
}

variable "protected_paths" {
  description = "Object keys no runner role may write or delete, globs allowed. Typically the key of the root that calls this module, which holds the bucket and key policies."
  type        = list(string)
  default     = []
}
