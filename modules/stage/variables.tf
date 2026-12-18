variable "namespace" {
  type        = string
  default     = "wl"
  description = "The namespace prefix"
}

variable "project" {
  type        = string
  description = "The name of the project."
}

variable "delimiter" {
  type        = string
  default     = "-"
  description = "Delimiter to be used between ID elements"
}

variable "stages" {
  description = "The list of stages to check."
  type        = list(string)
  default     = ["dev", "staging", "prod"]
}

variable "stage_dev" {
  description = "The name of the development stage, used to determine the value of the `dev` output."
  type        = string
  default     = "dev"
}

variable "stage_staging" {
  description = "The name of the staging stage, used to determine the value of the `staging` output."
  type        = string
  default     = "staging"
}

variable "stage_prod" {
  description = "The name of the production stage, used to determine the value of the `prod` output."
  type        = string
  default     = "prod"
}
