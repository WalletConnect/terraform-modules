locals {
  stages = merge(
    { for stage in toset(var.stages) : stage => stage },
    { for stage in toset(var.stages) : join(var.delimiter, [var.namespace, stage]) => stage },
    { for stage in toset(var.stages) : join(var.delimiter, [var.project, stage]) => stage },
    { for stage in toset(var.stages) : join(var.delimiter, [var.project, var.namespace, stage]) => stage },
    { for stage in toset(var.stages) : join(var.delimiter, [var.namespace, var.project, stage]) => stage },
  )

  stage = lookup(local.stages, terraform.workspace, terraform.workspace)
}
