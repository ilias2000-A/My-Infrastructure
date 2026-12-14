variable "aws_region" {
  description = "AWS region for the workload."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short name used to identify AWS resources."
  type        = string
  default     = "infrastructure-demo"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{0,22}[a-z0-9]$", var.project_name))
    error_message = "project_name must be 2-24 lowercase letters, digits, or hyphens, starting with a letter."
  }
}

variable "environment" {
  description = "Deployment environment."
  type        = string
  default     = "production"
}

variable "app_domain" {
  description = "Fully qualified DNS name for the application, such as app.example.com."
  type        = string
}

variable "route53_zone_id" {
  description = "ID of the existing public Route 53 hosted zone that contains app_domain."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR range for the workload VPC."
  type        = string
  default     = "10.40.0.0/16"
}

variable "container_image" {
  description = "Immutable container image URI (prefer an ECR image pinned by digest)."
  type        = string
}

variable "desired_count" {
  description = "Initial number of ECS tasks."
  type        = number
  default     = 2
}

variable "min_task_count" {
  description = "Minimum tasks maintained by ECS Service Auto Scaling."
  type        = number
  default     = 2
}

variable "max_task_count" {
  description = "Maximum tasks allowed by ECS Service Auto Scaling."
  type        = number
  default     = 6
}

variable "cpu_target_value" {
  description = "Target average ECS service CPU utilization for scaling."
  type        = number
  default     = 60
}

variable "log_retention_days" {
  description = "CloudWatch log retention period."
  type        = number
  default     = 30

  validation {
    condition = contains(
      [1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653],
      var.log_retention_days
    )
    error_message = "log_retention_days must be a supported CloudWatch Logs retention period."
  }
}
