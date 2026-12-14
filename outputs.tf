output "application_url" {
  description = "HTTPS URL for the deployed application."
  value       = "https://${var.app_domain}"
}

output "ecr_repository_url" {
  description = "Push the application image to this ECR repository."
  value       = aws_ecr_repository.app.repository_url
}
