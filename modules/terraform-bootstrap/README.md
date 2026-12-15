# terraform-bootstrap

Terraform state and secrets for one repo in one AWS account, in S3 instead of HCP Terraform.

It manages:

- **State bucket** (`bucket_name`): versioned, SSE-KMS, public access blocked, old versions kept 90 days (newest 50 always).
- **State key** (`alias/terraform-state-<repo>`): encrypts the bucket.
- **Secrets key** (`alias/terraform-secrets-<repo>`): encrypts the repo's SOPS file of Terraform secrets (provider tokens and secret variables). Optional, see below.
- **Runner roles** (`terraform-<repo>-<key>`): assumed by GitHub Actions through OIDC, and optionally by HCP Terraform runs (`tfc_subjects`).

Both keys are multi-region keys (`mrk-` IDs) with no replica, so a replica can be added in another region later without re-encrypting anything. Only the state admins can create or promote a replica (`kms:ReplicateKey`, `kms:UpdatePrimaryRegion`): a replica has its own key policy. Only they can move or delete the aliases (`kms:UpdateAlias`, `kms:DeleteAlias`), so an alias always points at its key. Still pin SOPS rules to the key ARN.

One call per repo per environment (AWS account), so each repo has its own bucket and keys, and several repos can share an account. The module does not decide how state keys are laid out inside the bucket: the caller's `backend` config does. It only takes the key globs each role may use (`state_paths`) and the keys runners must never write (`protected_paths`).

## Who can do what

| | State objects | State key | Secrets key | Bucket and key policies |
|---|---|---|---|---|
| `state_admins` (Identity Center users) | read, write | use | encrypt, decrypt | change |
| `admin_role_arns` (IAM roles) | read, write | use | encrypt, decrypt | change |
| `repo_admins` | no | no | encrypt, decrypt | no |
| This repo's runner roles | their `state_paths` only; plan roles write only lock files; never `protected_paths` | use | decrypt | no |
| Other repos' runner roles | no | no | no | no |
| Anyone else, any SSO role included | no | no | no | no |
| Account root user | break-glass | break-glass | break-glass | break-glass |

Everything is enforced with explicit denies in the bucket and key policies, so `AdministratorAccess` does not get around it. Identity Center users are matched by session name (`aws:userid` = `*:<username>`) on roles under `/aws-reserved/sso.amazonaws.com/`, which customers cannot create.

Uploads without encryption headers get the bucket default (SSE-KMS with the state key), so a backend config needs no `encrypt` or `kms_key_id`. Headers that name another algorithm or key are denied, and so is `aws:kms` without a key ID (S3 would use `aws/s3`).

Plan roles (`read_only = true`) also get the reads a plan needs that `ReadOnlyAccess` lacks (`ReadOnlyAccessGaps`, today `oam:ListTagsForResource`).

Metadata reads on the bucket (`s3:GetBucket*` and similar) stay open, so AWS Config, Access Analyzer and Security Hub can audit it.

## Files

| File | AWS resources |
|---|---|
| `state_s3.tf` | the state bucket and its settings and policy |
| `state_kms.tf` | the state KMS key, its policy and alias |
| `secrets_kms.tf` | the secrets KMS key, its policy and alias |
| `runner_iam.tf` | the runner IAM roles, their trust, managed policy and inline policies |

## A repo that already has a SOPS key

Set `create_secrets_key = false`. The module then creates no secrets key or alias, and gives the runner roles no grant for it. `repo_admins` must stay empty, and `secrets_key_arn` is null. If the runners must decrypt the existing key, grant it per role with `extra_statements`. The existing key keeps its own policy: this module does not protect it.

## Usage

This repository is public. Keep people, account IDs and internal names out of it and out of the caller's public code: the caller passes them in as variables. In a private caller repo they can live in its `vars/<env>.tfvars`. In a public one they come from its encrypted secrets file locally and from GitHub environment secrets (`TF_VAR_state_admins` and so on) in CI.

```hcl
module "state" {
  source = "github.com/WalletConnect/terraform-modules//modules/terraform-bootstrap?ref=<commit-sha>"

  github_org      = var.github_org
  github_repo     = var.github_repo
  bucket_name     = var.bucket_name
  state_admins    = var.state_admins # Identity Center usernames, e.g. ["alice@example.com"]
  repo_admins     = var.repo_admins
  roles           = var.roles
  protected_paths = var.protected_paths
}
```

With, for example:

```hcl
roles = {
  plan = {
    subjects       = ["pull_request", "ref:refs/heads/main"]
    managed_policy = "arn:aws:iam::aws:policy/ReadOnlyAccess"
    state_paths    = ["terraform/my-org/my-service/*/staging/terraform.tfstate"]
    read_only      = true
  }
  apply = {
    subjects       = ["environment:Staging"]
    managed_policy = "arn:aws:iam::aws:policy/AdministratorAccess"
    state_paths    = ["terraform/my-org/my-service/*/staging/terraform.tfstate"]
  }
}
protected_paths = ["terraform/my-org/my-service/bootstrap/staging/terraform.tfstate"]
```

## Runner roles

One role per trust level, so a job that runs unreviewed code cannot apply:

- **plan:** `pull_request` and the default branch. `ReadOnlyAccess` plus `extra_statements` for what a plan must read. `read_only = true`: it writes only lock files.
- **apply:** only GitHub environment subjects (`environment:<name>`), and the environment must have required reviewers. Never give a job that checks out a PR or an input ref an apply role.
- **apply for throwaway environments** (dev pools): its own role, with `state_paths` limited to their keys, so it can never touch the main state.

### HCP Terraform runs

While roots still run in HCP Terraform, `tfc_subjects` lets its dynamic credentials assume the same roles: the plan role for `run_phase:plan` (set it as `TFC_AWS_PLAN_ROLE_ARN`), the apply role for `run_phase:apply` (`TFC_AWS_APPLY_ROLE_ARN`). Name each workspace; the module refuses a wildcard workspace and refuses `run_phase:plan` on a role that is not `read_only`, because speculative plans run code from pull requests. The runs then get into the bucket and keys like any runner role, to read other roots' state or the secrets file.

Trusting HCP Terraform means whoever controls its token signing can assume these roles. Use it for a migration only, and remove the subjects when the last root has moved.

## Applying from HCP Terraform

A root whose state still lives in HCP Terraform can create everything in one apply, with no step by hand. Pass the ARN of the workspace's run role (`TFC_AWS_RUN_ROLE_ARN`) in `admin_role_arns`:

```hcl
admin_role_arns = [var.tfc_run_role_arn] # e.g. arn:aws:iam::<account>:role/<run role>
```

Without it the first apply fails. KMS refuses to create a key whose policy would lock its creator out of `kms:PutKeyPolicy`, and the bucket policy would deny the run role every later read and change of the bucket.

Once the resources exist, a state admin moves the root's backend to the bucket. The admin role keeps its access until it is removed from `admin_role_arns`.

Every workspace that can assume the run role gets this access. Check the role's trust policy first: a subject like `organization:<org>:project:*:workspace:*:run_phase:*` lets every workspace in the organization in.

## Rules for callers

- The root that calls this module is applied only by a state admin with the Administrator SSO role, or by a pipeline whose role is in `admin_role_arns`. Never by a runner role: the policies deny bucket and key changes to them.
- Adding or removing a `state_admins` entry needs infra owner approval, not a regular PR review.
- Once the objects are in state, nobody changes them by hand.

## First run in an account

Terraform cannot keep its state in a bucket that does not exist yet. Unless the root applies from HCP Terraform (above), once per repo and account:

1. **By hand, with the AWS CLI:** the bucket, the keys with `--multi-region` (this cannot change later), their aliases `alias/terraform-state-<repo>` and, unless `create_secrets_key = false`, `alias/terraform-secrets-<repo>`, and SSE-KMS on the bucket with the state key. No policies: the account's default key policy is enough until step 3.
2. **Import:** the caller's bootstrap root, with its S3 backend pointing at that bucket, imports `module.<name>.aws_s3_bucket.state`, `module.<name>.aws_kms_key.state`, `module.<name>.aws_kms_alias.state`, and with the secrets key `module.<name>.aws_kms_key.secrets[0]` and `module.<name>.aws_kms_alias.secrets[0]` (import IDs: bucket name, key ID, alias name). Runner roles that already exist are imported as `module.<name>.aws_iam_role.terraform["terraform-<repo>-<key>"]`.
3. **Apply:** a reviewed `terraform plan -target=module.<name>` then `apply`. It sets versioning, lifecycle and tags, creates the roles, and puts the key policies, the role policies and the bucket policy. The plan must replace and delete nothing. Run it as one of `state_admins`: the bucket and key policies lock everyone else out.

Prerequisite: the GitHub OIDC provider `token.actions.githubusercontent.com` exists in the account, and with `tfc_subjects` the HCP Terraform one (`app.terraform.io`, audience `aws.workload.identity`).

## Limits

- Another human admin can still edit a `terraform-*` role's trust policy. Closing that needs an SCP (an org-level change) or an alert.
- A plan role runs code from pull requests, which can print state it can read.
- Reviewers who approve an apply job can make it read state.
