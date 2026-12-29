# ---------------------------------------------------------------------------
# ALB target group (port 3999) and HTTPS listener (port 8443) on the
# existing frontend ECS ALB, forwarding to the ai-service ECS tasks.
# ---------------------------------------------------------------------------

resource "aws_lb_target_group" "ai_service_public" {
  name        = "${local.name_prefix}-ai-pub-tg"
  port        = 3999
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  health_check {
    enabled             = true
    path                = "/"
    port                = "traffic-port"
    protocol            = "HTTP"
    matcher             = "200-399"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 3
    unhealthy_threshold = 3
  }

  tags = {
    Name      = "${local.name_prefix}-ai-pub-tg"
    Component = "ai-service"
  }
}

resource "aws_lb_listener" "ai_service_public_https" {
  load_balancer_arn = aws_lb.frontend_ecs.arn
  port              = 8443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = data.aws_acm_certificate.rorr_club.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.ai_service_public.arn
  }

  tags = {
    Name = "${local.name_prefix}-ai-service-public-https"
  }
}
