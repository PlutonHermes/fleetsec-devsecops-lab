variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "project" {
  type    = string
  default = "fleetsec"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "account_id" {
  type    = string
  default = "123456789012"
}
