# ---------------------------------------------------------------------------
# LwRC+ ECS resources.
#
# Phase A  rorr-lol-lwrc-cli     RunTask-only CLI (cache fill / QC)
# Phase B  rorr-lol-lwrc-compute RunTask-only Python compute worker (added later)
# Phase C  rorr-lol-lwrc         Always-on service (Phase 7, added later)
#
# Shared log group: /ecs/rorr-lol-lwrc  (stream prefix differs per task type).
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "lwrc" {
  name              = "/ecs/rorr-lol-lwrc"
  retention_in_days = 14

  tags = {
    Name      = "/ecs/rorr-lol-lwrc"
    Component = "lwrc"
  }
}

# ---------------------------------------------------------------------------
# Phase A — CLI task definition (rorr-lol-lwrc-cli)
#
# RunTask only — no ECS service. Arguments are passed as a command override
# at RunTask time (e.g. --pool lck --dry-run --limit 50).
# CPU 1 vCPU / 2 GB: fits one game's input rows (~23 k rows) in memory.
# Image: shared rorr-lol-backend:latest (LwRC CLI ships in the same image).
# Fargate on-demand only: a full-pool run takes ~2 h; Spot reclaim would
# require a full restart.
# Short path dist/lwrc-cli is not used — shared-library resolution breaks
# (see Dockerfile comment); the full path is required.
# ---------------------------------------------------------------------------
resource "aws_ecs_task_definition" "lwrc_cli" {
  family                   = "rorr-lol-lwrc-cli"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 1024
  memory                   = 2048
  execution_role_arn       = aws_iam_role.rorr_lol_execution_role.arn
  task_role_arn            = aws_iam_role.rorr_lol_lwrc_task_role.arn

  container_definitions = jsonencode([
    {
      name      = "rorr-lol-lwrc-cli"
      image     = "${aws_ecr_repository.lol_backend.repository_url}:latest"
      essential = true
      command   = ["node", "dist/apps/rorr-lol-lwrc/apps/rorr-lol-lwrc/src/cli.js"]

      environment = [
        { name = "APP_ENV", value = var.env },
        { name = "AWS_REGION", value = var.region },
      ]

      secrets = [
        { name = "RORR_SECRET_JSON", valueFrom = data.aws_secretsmanager_secret.rorr.arn },
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.lwrc.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "rorr-lol-lwrc-cli"
        }
      }
    }
  ])

  tags = {
    Name      = "rorr-lol-lwrc-cli"
    Component = "lwrc"
  }
}

# ---------------------------------------------------------------------------
# Phase B — compute task definition (rorr-lol-lwrc-compute)
#
# RunTask only — no ECS service. --once flag runs one batch and exits.
# CPU 2 vCPU / 6 GB: covers intl full-pool training (measured peak 1.1 GB,
# 6 GB gives comfortable headroom).
# No secrets injected: the compute image reads rorr/{env}/database at runtime
# via the task role (rorr-lol-lwrc-task-role has rorr/{env}/* GetSecretValue).
# Same pattern as NestJS libs/config config loader.
# ---------------------------------------------------------------------------
resource "aws_ecs_task_definition" "lwrc_compute" {
  family                   = "rorr-lol-lwrc-compute"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 2048
  memory                   = 6144
  execution_role_arn       = aws_iam_role.rorr_lol_execution_role.arn
  task_role_arn            = aws_iam_role.rorr_lol_lwrc_task_role.arn

  container_definitions = jsonencode([
    {
      name      = "rorr-lol-lwrc-compute"
      image     = "${aws_ecr_repository.lwrc_compute.repository_url}:latest"
      essential = true
      command   = ["lwrc-compute", "--once"]

      environment = [
        { name = "APP_ENV", value = var.env },
        { name = "AWS_REGION", value = var.region },
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.lwrc.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "rorr-lol-lwrc-compute"
        }
      }
    }
  ])

  tags = {
    Name      = "rorr-lol-lwrc-compute"
    Component = "lwrc"
  }
}

# ---------------------------------------------------------------------------
# Phase C — always-on service (rorr-lol-lwrc)
#
# Two containers in one task (2 vCPU / 6 GB total):
#   ① NestJS  rorr-lol-backend:latest        — game-end trigger, admin API
#              port 8080, memoryReservation 1536 MB
#   ② Python  rorr-lol-lwrc-compute:latest   — 10-s polling compute worker
#              memoryReservation 4096 MB
#
# Both read secrets at runtime via the task role; no secrets block in the
# task definition (same pattern as Phase B).
#
# minimumHealthyPercent 0 / maximumPercent 100: deploy replaces the old task
# before starting the new one, preventing two instances from claiming the same
# batch. DB advisory locks guard against overlap in any case, but avoiding
# overlap entirely is preferred.
#
# stopTimeout 120 s: NestJS stops between games; compute worker marks an
# in-progress run as failed and exits within the window. ECS Fargate
# stopTimeout maximum is 120 s.
#
# DEV desired_count 1 / prod desired_count 0:
#   prod rorr-lol-backend image does not contain LwRC code until the promote
#   PR is merged; prod rorr-lol-lwrc-compute ECR is empty (0 images as of
#   2026-12-15). Set to 1 when the promote deployment is done.
# ---------------------------------------------------------------------------
resource "aws_ecs_task_definition" "lwrc_service" {
  family                   = "rorr-lol-lwrc"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 2048
  memory                   = 6144
  execution_role_arn       = aws_iam_role.rorr_lol_execution_role.arn
  task_role_arn            = aws_iam_role.rorr_lol_lwrc_task_role.arn

  container_definitions = jsonencode([
    {
      name              = "rorr-lol-lwrc"
      image             = "${aws_ecr_repository.lol_backend.repository_url}:latest"
      essential         = true
      command           = ["node", "dist/apps/rorr-lol-lwrc/apps/rorr-lol-lwrc/src/main.js"]
      memoryReservation = 1536
      stopTimeout       = 120
      portMappings      = [{ containerPort = 8080, protocol = "tcp" }]

      environment = [
        { name = "APP_ENV", value = var.env },
        { name = "AWS_REGION", value = var.region },
      ]

      healthCheck = {
        command     = ["CMD-SHELL", "node -e \"fetch('http://127.0.0.1:8080/health').then(r=>process.exit(r.ok?0:1),()=>process.exit(1))\""]
        interval    = 30
        timeout     = 5
        retries     = 3
        startPeriod = 120
      }

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.lwrc.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "rorr-lol-lwrc"
        }
      }
    },
    {
      name              = "rorr-lol-lwrc-compute"
      image             = "${aws_ecr_repository.lwrc_compute.repository_url}:latest"
      essential         = true
      memoryReservation = 4096
      stopTimeout       = 120

      environment = [
        { name = "APP_ENV", value = var.env },
        { name = "AWS_REGION", value = var.region },
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.lwrc.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "rorr-lol-lwrc-compute"
        }
      }
    },
  ])

  tags = {
    Name      = "rorr-lol-lwrc"
    Component = "lwrc"
  }
}

resource "aws_ecs_service" "lwrc" {
  name            = "rorr-lol-lwrc"
  cluster         = aws_ecs_cluster.backend.id
  task_definition = aws_ecs_task_definition.lwrc_service.arn
  desired_count   = var.env == "prod" ? 0 : 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.lwrc_ecs.id, aws_security_group.backend_ecs.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.lwrc_admin.arn
    container_name   = "rorr-lol-lwrc"
    container_port   = 8080
  }

  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100

  lifecycle {
    ignore_changes = [task_definition, desired_count]
  }

  tags = {
    Name      = "rorr-lol-lwrc"
    Component = "lwrc"
  }
}
