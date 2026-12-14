variable "bucket_name" {
  description = "Globally unique S3 bucket name for the application Terraform state."
  type        = string
}

variable "aws_region" {
  description = "Region in which to create the state bucket."
  type        = string
  default     = "us-east-1"
}
