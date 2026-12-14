# ---------------------------------------------------------------------------
# LwRC admin ALB — dedicated internet-facing ALB for the LwRC admin API.
#
# No DNS record is created here; attach a rorr.club CNAME manually when ready.
# TLS: existing *.rorr.club wildcard ACM certificate.
# Security: app-level X-Admin-Key token auth in NestJS (token from
# rorr/{env}/lwrc secret). Add WAF IP allowlist when needed.
# ---------------------------------------------------------------------------

# Security group for the admin ALB (internet-facing, HTTPS only).
resource "aws_security_group" "lwrc_alb" {
  name        = "${local.name_prefix}-lwrc-admin-alb-sg"
  description = "LwRC admin ALB inbound HTTPS"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTPS from anywhere"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name      = "${local.name_prefix}-lwrc-admin-alb-sg"
    Component = "lwrc"
  }
}

# Security group for the lwrc ECS service tasks.
# Inbound: port 8080 from the admin ALB only. Outbound: all (DB, Secrets Manager).
resource "aws_security_group" "lwrc_ecs" {
  name        = "${local.name_prefix}-lwrc-ecs-sg"
  description = "LwRC ECS service tasks inbound from admin ALB"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "Admin API from lwrc admin ALB"
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.lwrc_alb.id]
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name      = "${local.name_prefix}-lwrc-ecs-sg"
    Component = "lwrc"
  }
}

resource "aws_lb" "lwrc_admin" {
  name               = "${local.name_prefix}-admin-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.lwrc_alb.id]
  subnets            = aws_subnet.public[*].id

  tags = {
    Name      = "${local.name_prefix}-admin-alb"
    Component = "lwrc"
  }
}

resource "aws_lb_target_group" "lwrc_admin" {
  name        = "${local.name_prefix}-lwrc-admin-tg"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  health_check {
    enabled             = true
    path                = "/health"
    port                = "traffic-port"
    protocol            = "HTTP"
    matcher             = "200-399"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 3
    unhealthy_threshold = 3
  }

  tags = {
    Name      = "${local.name_prefix}-lwrc-admin-tg"
    Component = "lwrc"
  }
}

# HTTPS listener — existing *.rorr.club wildcard ACM certificate.
resource "aws_lb_listener" "lwrc_admin_https" {
  load_balancer_arn = aws_lb.lwrc_admin.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = data.aws_acm_certificate.rorr_club.arn

  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      status_code  = "404"
    }
  }

  tags = {
    Name = "${local.name_prefix}-lwrc-admin-https"
  }
}


# Allow only admin API paths; everything else returns 404 from the default action.
resource "aws_lb_listener_rule" "lwrc_admin_api" {
  listener_arn = aws_lb_listener.lwrc_admin_https.arn
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.lwrc_admin.arn
  }

  condition {
    path_pattern {
      values = ["/v1/admin/lwrc/*"]
    }
  }
}

output "lwrc_admin_alb_dns" {
  description = "LwRC admin ALB DNS name (create a rorr.club CNAME pointing here)"
  value       = aws_lb.lwrc_admin.dns_name
}
