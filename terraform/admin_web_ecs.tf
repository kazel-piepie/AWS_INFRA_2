# ---------------------------------------------------------------------------
# Admin web ECS infrastructure: ECR, ECS service on existing frontend cluster,
# ALB listener on port 8443 of the existing frontend ECS ALB.
# No CloudFront — admin access is restricted at ALB SG level.
# ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# ECR repository for the admin web Docker image.
# ---------------------------------------------------------------------------
resource "aws_ecr_repository" "admin_web" {
  name                 = "${local.name_prefix}-admin-web"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name      = "${local.name_prefix}-admin-web"
    Component = "admin-web"
  }
}

resource "aws_ecr_lifecycle_policy" "admin_web" {
  repository = aws_ecr_repository.admin_web.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last 10 images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}

# ---------------------------------------------------------------------------
# Security group for admin web ECS tasks.
# Allows inbound only from the shared frontend ECS ALB SG.
# ---------------------------------------------------------------------------
resource "aws_security_group" "admin_web_task" {
  name        = "${local.name_prefix}-admin-web-task-sg"
  description = "RORR admin web ECS Fargate tasks"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "App traffic from frontend ECS ALB"
    from_port       = var.admin_web_container_port
    to_port         = var.admin_web_container_port
    protocol        = "tcp"
    security_groups = [aws_security_group.frontend_ecs_alb.id]
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.name_prefix}-admin-web-task-sg"
  }
}

# ---------------------------------------------------------------------------
# ALB target group and listener (port 8443 on the existing frontend ECS ALB).
# ---------------------------------------------------------------------------
resource "aws_lb_target_group" "admin_web" {
  name        = "${local.name_prefix}-admin-web-tg"
  port        = var.admin_web_container_port
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  health_check {
    enabled             = true
    path                = var.admin_web_health_check_path
    port                = "traffic-port"
    protocol            = "HTTP"
    matcher             = "200-399"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 3
    unhealthy_threshold = 3
  }

  tags = {
    Name      = "${local.name_prefix}-admin-web-tg"
    Component = "admin-web"
  }
}

resource "aws_lb_listener" "admin_web_https" {
  load_balancer_arn = aws_lb.frontend_ecs.arn
  port              = 8443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = data.aws_acm_certificate.rorr_club.arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.admin_web.arn
  }

  tags = {
    Name = "${local.name_prefix}-admin-web-https"
  }
}

# ---------------------------------------------------------------------------
# CloudWatch log group.
# ---------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "admin_web" {
  name              = "/ecs/${local.name_prefix}-admin-web"
  retention_in_days = 14

  tags = {
    Name      = "${local.name_prefix}-admin-web"
    Component = "admin-web"
  }
}

# ---------------------------------------------------------------------------
# Task execution role.
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "admin_web_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "admin_web_task_execution" {
  name               = "${local.name_prefix}-admin-web-exec-role"
  assume_role_policy = data.aws_iam_policy_document.admin_web_assume.json

  tags = {
    Name      = "${local.name_prefix}-admin-web-exec-role"
    Component = "admin-web"
  }
}

resource "aws_iam_role_policy_attachment" "admin_web_task_execution_managed" {
  role       = aws_iam_role.admin_web_task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

data "aws_iam_policy_document" "admin_web_logs_create" {
  statement {
    sid       = "CreateAdminWebLogGroup"
    effect    = "Allow"
    actions   = ["logs:CreateLogGroup"]
    resources = ["arn:aws:logs:${local.region_id}:${local.account_id}:log-group:/ecs/${local.name_prefix}-admin-web:*"]
  }
}

resource "aws_iam_role_policy" "admin_web_logs_create" {
  name   = "${local.name_prefix}-admin-web-logs-create"
  role   = aws_iam_role.admin_web_task_execution.id
  policy = data.aws_iam_policy_document.admin_web_logs_create.json
}

# ---------------------------------------------------------------------------
# Task role (application runtime permissions).
# ---------------------------------------------------------------------------
resource "aws_iam_role" "admin_web_task" {
  name               = "${local.name_prefix}-admin-web-task-role"
  assume_role_policy = data.aws_iam_policy_document.admin_web_assume.json

  tags = {
    Name      = "${local.name_prefix}-admin-web-task-role"
    Component = "admin-web"
  }
}

data "aws_iam_policy_document" "admin_web_exec_ssm" {
  statement {
    sid    = "AllowEcsExecSsmMessages"
    effect = "Allow"
    actions = [
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "admin_web_exec_ssm" {
  name   = "${local.name_prefix}-admin-web-exec-ssm"
  role   = aws_iam_role.admin_web_task.id
  policy = data.aws_iam_policy_document.admin_web_exec_ssm.json
}

data "aws_iam_policy_document" "admin_web_secrets" {
  statement {
    sid     = "ReadRorrSecret"
    effect  = "Allow"
    actions = ["secretsmanager:GetSecretValue"]
    resources = [data.aws_secretsmanager_secret.rorr.arn]
  }
}

resource "aws_iam_role_policy" "admin_web_secrets" {
  name   = "${local.name_prefix}-admin-web-secrets"
  role   = aws_iam_role.admin_web_task.id
  policy = data.aws_iam_policy_document.admin_web_secrets.json
}

# ---------------------------------------------------------------------------
# Task definition.
# ---------------------------------------------------------------------------
resource "aws_ecs_task_definition" "admin_web" {
  family                   = "${local.name_prefix}-admin-web-task"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.admin_web_cpu
  memory                   = var.admin_web_memory
  execution_role_arn       = aws_iam_role.admin_web_task_execution.arn
  task_role_arn            = aws_iam_role.admin_web_task.arn

  container_definitions = jsonencode([
    {
      name      = "admin-web"
      image     = "${aws_ecr_repository.admin_web.repository_url}:latest"
      essential = true

      portMappings = [
        {
          containerPort = var.admin_web_container_port
          protocol      = "tcp"
        }
      ]

      environment = [
        { name = "ENV", value = var.env },
        { name = "AWS_REGION", value = var.region }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.admin_web.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "admin-web"
        }
      }
    }
  ])

  tags = {
    Name      = "${local.name_prefix}-admin-web-task"
    Component = "admin-web"
  }
}

# ---------------------------------------------------------------------------
# ECS service (on existing frontend ECS cluster).
# ---------------------------------------------------------------------------
resource "aws_ecs_service" "admin_web" {
  name            = "${local.name_prefix}-admin-web-service"
  cluster         = aws_ecs_cluster.frontend_ecs.id
  task_definition = aws_ecs_task_definition.admin_web.arn
  desired_count   = var.admin_web_desired_count
  launch_type     = "FARGATE"

  enable_execute_command = true

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.admin_web_task.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.admin_web.arn
    container_name   = "admin-web"
    container_port   = var.admin_web_container_port
  }

  lifecycle {
    ignore_changes = [task_definition, desired_count]
  }

  depends_on = [aws_lb_listener.admin_web_https]

  tags = {
    Name      = "${local.name_prefix}-admin-web-service"
    Component = "admin-web"
  }
}

# ---------------------------------------------------------------------------
# Persist the admin_web group into ai/rorr-infra/${env} after apply.
# Read-modify-write merge (jq) so other keys in the secret are preserved.
# ---------------------------------------------------------------------------
resource "null_resource" "admin_web_secret" {
  triggers = {
    alb_dns      = aws_lb.frontend_ecs.dns_name
    cluster_name = aws_ecs_cluster.frontend_ecs.name
    service_name = aws_ecs_service.admin_web.name
    ecr_url      = aws_ecr_repository.admin_web.repository_url
    secret_id    = data.aws_secretsmanager_secret.rorr_infra.id
  }

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]
    command     = <<-EOT
      set -euo pipefail

      GROUP=$(jq -n \
        --arg alb_dns   "${aws_lb.frontend_ecs.dns_name}" \
        --arg alb_port  "8443" \
        --arg cluster   "${aws_ecs_cluster.frontend_ecs.name}" \
        --arg service   "${aws_ecs_service.admin_web.name}" \
        --arg ecr       "${aws_ecr_repository.admin_web.repository_url}" \
        --arg iamuser   "${aws_iam_user.admin_web_cicd.name}" \
        --arg keysecret "${aws_secretsmanager_secret.admin_web_cicd_key.name}" \
        '{
          "admin_web": {
            alb: {
              dns:  $alb_dns,
              port: $alb_port
            },
            ecs: {
              cluster_name:   $cluster,
              service_name:   $service,
              ecr_repository: $ecr
            },
            cicd: {
              iam_user:    $iamuser,
              secret_name: $keysecret
            }
          }
        }')

      CURRENT=$(aws secretsmanager get-secret-value \
        --secret-id "${data.aws_secretsmanager_secret.rorr_infra.id}" \
        --region "${var.region}" \
        --query SecretString --output text --no-cli-pager)

      UPDATED=$(echo "$CURRENT" | jq --argjson group "$GROUP" '. * $group')

      aws secretsmanager put-secret-value \
        --secret-id "${data.aws_secretsmanager_secret.rorr_infra.id}" \
        --region "${var.region}" \
        --secret-string "$UPDATED" \
        --no-cli-pager
    EOT
  }

  depends_on = [
    aws_ecs_service.admin_web,
  ]
}
