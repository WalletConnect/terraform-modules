locals {
  # Valid values for ECS Fargate from https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task-cpu-memory-error.html
  ecs_valid_cpu = [
    256,
    512,
    1024,
    2048,
    4096,
    8192,
    16384,
  ]
  ecs_valid_memory = {
    256   = [512, 1024, 2048],
    512   = [1024, 2048, 3072, 4096],
    1024  = [for s in range(2, 9) : (s * 1024)],
    2048  = [for s in range(4, 17) : (s * 1024)],
    4096  = [for s in range(8, 31) : (s * 1024)],
    8192  = [for s in range(16, 61) : (s * 1024)],
    16384 = [for s in range(32, 121) : (s * 1024)],
  }

  total_cpu    = pow(2, ceil(log(var.cpu, 2)))
  total_memory = ceil(var.memory / 1024) * 1024

  total_cpu_validated    = contains(local.ecs_valid_cpu, local.total_cpu) ? local.total_cpu : file("[Error] CPU value ${local.total_cpu} is not valid")
  total_memory_validated = contains(local.ecs_valid_memory[local.total_cpu], local.total_memory) ? local.total_memory : file("[Error] Memory value ${local.total_memory} is not valid for CPU value ${local.total_cpu}")
}
