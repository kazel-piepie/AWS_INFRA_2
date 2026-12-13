# ---------------------------------------------------------------------------
# LwRC+ IAM task role — shared by the CLI (Phase A) and compute (Phase B)
# task definitions.
# No MSK / Redis / Kafka access needed: LwRC reads rorr_datacenter DB only.
# ---------------------------------------------------------------------------

resource "aws_iam_role" "rorr_lol_lwrc_task_role" {
  name               = "rorr-lol-lwrc-task-role"
  assume_role_policy = data.aws_iam_policy_document.backend_ecs_assume.json

  tags = {
    Name      = "rorr-lol-lwrc-task-role"
    Component = "lwrc"
  }
}

data "aws_iam_policy_document" "rorr_lol_lwrc" {
  # Config loader reads database / riot / kafka / redis / ecs-services at
  # startup via the shared secret path. Scoped to rorr/${var.env}/* so the
  # same role works for every concern without individual secret ARNs.
  statement {
    sid       = "AppSecrets"
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = ["arn:aws:secretsmanager:${local.region_id}:${local.account_id}:secret:rorr/${var.env}/*"]
  }

  statement {
    sid       = "Logs"
    effect    = "Allow"
    actions   = ["logs:*"]
    resources = [aws_cloudwatch_log_group.lwrc.arn]
  }
}

resource "aws_iam_role_policy" "rorr_lol_lwrc_task_policy" {
  name   = "rorr-lol-lwrc-task-policy"
  role   = aws_iam_role.rorr_lol_lwrc_task_role.id
  policy = data.aws_iam_policy_document.rorr_lol_lwrc.json
}
