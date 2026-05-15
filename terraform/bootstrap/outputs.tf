output "state_bucket_name" {
  description = "Bucket S3 usado pelo backend do Terraform."
  value       = aws_s3_bucket.state.bucket
}

output "lock_table_name" {
  description = "Tabela DynamoDB usada para lock do state."
  value       = aws_dynamodb_table.locks.name
}
