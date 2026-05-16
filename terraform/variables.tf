variable "aws_region" {
  description = "Regiao onde a EC2 sera criada."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefixo usado nos nomes e tags dos recursos."
  type        = string
  default     = "asap-tt"
}

variable "instance_type" {
  description = "Tipo da EC2. t3.micro ajuda a ficar no Free Tier; instancias maiores rodam Kind com mais folga."
  type        = string
  default     = "t3.micro"
}

variable "public_key_path" {
  description = "Caminho da chave publica SSH que sera cadastrada na AWS."
  type        = string
  default     = "~/.ssh/id_rsa.pub"
}

variable "admin_ssh_cidr" {
  description = "IP/CIDR liberado para SSH administrativo, por exemplo 203.0.113.10/32."
  type        = string
}

variable "root_volume_size" {
  description = "Tamanho do disco da EC2 em GiB."
  type        = number
  default     = 30
}

variable "github_org" {
  description = "Organizacao do GitHub autorizada a assumir a role via OIDC."
  type        = string
  default     = "TT-AsapTech"
}

variable "github_repository" {
  description = "Repositorio autorizado a assumir a role via OIDC."
  type        = string
  default     = "asap-tt"
}

variable "github_oidc_branches" {
  description = "Branches autorizadas a usar OIDC no deploy."
  type        = list(string)
  default     = ["master", "main"]
}
