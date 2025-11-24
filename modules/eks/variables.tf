variable "cluster_name" {}
variable "cluster_version" {}

variable "cluster_role_arn" {}
variable "node_role_arn" {}

variable "cluster_role_depends_on" {
  type = any
}


variable "private_subnets" {
  type = list(string)
}

variable "node_desired" {}
variable "node_min" {}
variable "node_max" {}

variable "instance_type" {}
