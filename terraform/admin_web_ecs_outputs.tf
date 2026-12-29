output "admin_web_alb_dns" {
  description = "Frontend ECS ALB DNS name (admin web direct entry on port 8443)"
  value       = aws_lb.frontend_ecs.dns_name
}

output "admin_web_cluster_name" {
  description = "ECS cluster name hosting the admin web service"
  value       = aws_ecs_cluster.frontend_ecs.name
}

output "admin_web_service_name" {
  description = "Admin web ECS service name"
  value       = aws_ecs_service.admin_web.name
}

output "admin_web_ecr_repository_url" {
  description = "Admin web ECR repository URL"
  value       = aws_ecr_repository.admin_web.repository_url
}

output "admin_web_cicd_key_secret_arn" {
  description = "ARN of the secret holding the admin web CI/CD access key"
  value       = aws_secretsmanager_secret.admin_web_cicd_key.arn
}
