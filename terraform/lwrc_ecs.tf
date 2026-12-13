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
# DB credentials via RORR_DATABASE_SECRET_JSON: full secret ARN in valueFrom
# so the app reads the JSON and builds its own connection string (no #key).
# Same task role as CLI (rorr-lol-lwrc-task-role).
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

      secrets = [
        { name = "RORR_DATABASE_SECRET_JSON", valueFrom = data.aws_secretsmanager_secret.rorr_lol_database.arn },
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

