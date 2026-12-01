variable "aws_region" {
  default = "us-east-1"
}

variable "instance_type" {
  description = "Tipo de EC2 para K3s y MongoDB"
  default     = "t3.small"
}

variable "k3s_token" {
  description = "Token fijo para unir los workers al master de K3s"
  default     = "BodegaPeiranoK3sToken2026SuperSeguro"
  sensitive   = true
}

variable "k3s_version" {
  description = "Version fija de K3s para master y workers (evita incompatibilidades)"
  default     = "v1.37.2+k3s1"
}

variable "rds_username" {
  default = "adminsql"
}

variable "rds_password" {
  default   = "YourStrongPassword2026"
  sensitive = true
}