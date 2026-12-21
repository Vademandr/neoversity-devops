variable "name" { type = string }
variable "admin" { type = string }
variable "private_subnets" { type = list(string) }
variable "public_cidrs" { type = list(string) }
variable "kubernetes_version" { type = string }
variable "nodes" {
  type = object({ instance_type = string, min = number, desired = number, max = number })
}
