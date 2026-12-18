output "cpu" {
  description = "The closest valid upper bound for number of CPUs."
  value       = local.total_cpu_validated
}

output "memory" {
  description = "The closest valid upper bound for amount of memory in MB."
  value       = local.total_memory_validated
}
