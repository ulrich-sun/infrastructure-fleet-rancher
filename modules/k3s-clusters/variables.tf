variable "cluster_count" {
  type    = number
  default = 5

  validation {
    condition     = var.cluster_count == 5
    error_message = "Cette configuration attend exactement cinq clusters."
  }
}

variable "environment" {
  type    = string
  default = "development"
}

variable "instance_type" {
  type    = string
  default = "t3.medium"
}

variable "root_volume_size" {
  type    = number
  default = 30
}

variable "ssh_key_name" {
  description = "Nom de la paire de cles EC2 generee par Terraform."
  type        = string
  default     = "k3s-terraform"
}

variable "artifacts_directory" {
  description = "Repertoire absolu recevant la cle SSH et le script kubeconfig."
  type        = string
}

variable "admin_cidr" {
  description = "IP publique du laptop au format CIDR, par exemple 203.0.113.10/32."
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0))
    error_message = "admin_cidr doit etre un CIDR valide."
  }
}

variable "k3s_version" {
  description = "Version K3s; vide signifie la version stable courante."
  type        = string
  default     = ""
}
