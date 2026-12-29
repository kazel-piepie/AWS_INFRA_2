output "ai_service_public_alb_dns" {
  description = "Frontend ECS ALB DNS name (ai-service public entry on port 8443)"
  value       = aws_lb.frontend_ecs.dns_name
}

output "ai_service_public_target_group_arn" {
  description = "Target group ARN for ai-service public access on port 3999"
  value       = aws_lb_target_group.ai_service_public.arn
}
