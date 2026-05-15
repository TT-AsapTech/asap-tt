variable "aws_region" {
  description = "Regiao onde o bucket de state sera criado."
  type        = string
  default     = "us-east-1"
}

variable "state_bucket_name" {
  description = "Nome unico do bucket S3 que vai guardar o state."
  type        = string
}

variable "lock_table_name" {
  description = "Nome da tabela DynamoDB usada para lock do Terraform."
  type        = string
  default     = "asap-tt-terraform-locks"
}
