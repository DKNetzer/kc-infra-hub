variable "hub_project_id" {
  default = "jutomate-playground-hub"
}

variable "spoke_project_id" {
  default = "jutomate-playground"
}

variable "region" {
  default = "us-central1"
}

# The environment keys we will loop through
variable "environments" {
  type    = list(string)
  default = ["dev", "test", "prod"]
}