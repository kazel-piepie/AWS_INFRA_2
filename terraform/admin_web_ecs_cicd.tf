# ---------------------------------------------------------------------------
# Dedicated IAM user for admin web CI/CD: push Docker images to ECR
# and update the ECS service. Least privilege only.
# ---------------------------------------------------------------------------

locals {
  admin_web_service_arn = "arn:aws:ecs:${local.region_id}:${local.account_id}:service/${aws_ecs_cluster.frontend_ecs.name}/${aws_ecs_service.admin_web.name}"

  admin_web_cicd_secret_arns = [
    "arn:aws:secretsmanager:${local.region_id}:${local.account_id}:secret:ai/rorr-infra/${var.env}-*",
  ]
}

resource "aws_iam_user" "admin_web_cicd" {
  name = "${local.name_prefix}-admin-web-cicd"
  path = "/cicd/"

  tags = {
    Name      = "${local.name_prefix}-admin-web-cicd"
    Component = "admin-web"
    Purpose   = "git-cicd-deploy"
  }
}

resource "aws_iam_access_key" "admin_web_cicd" {
  user = aws_iam_user.admin_web_cicd.name
}

data "aws_iam_policy_document" "admin_web_cicd" {
  statement {
    sid    = "ReadInfraSecret"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]
    resources = local.admin_web_cicd_secret_arns
  }

  statement {
    sid       = "EcrAuth"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "EcrAdminWebRepo"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
    ]
    resources = [aws_ecr_repository.admin_web.arn]
  }

  statement {
    sid    = "DeployAdminWebService"
    effect = "Allow"
    actions = [
      "ecs:UpdateService",
      "ecs:DescribeServices",
    ]
    resources = [local.admin_web_service_arn]
  }

  statement {
    sid    = "AdminWebTaskDefinition"
    effect = "Allow"
    actions = [
      "ecs:RegisterTaskDefinition",
      "ecs:DescribeTaskDefinition",
    ]
    resources = ["*"]
  }

  statement {
    sid     = "PassAdminWebRoles"
    effect  = "Allow"
    actions = ["iam:PassRole"]
    resources = [
      aws_iam_role.admin_web_task_execution.arn,
      aws_iam_role.admin_web_task.arn,
    ]
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_user_policy" "admin_web_cicd" {
  name   = "${local.name_prefix}-admin-web-cicd-policy"
  user   = aws_iam_user.admin_web_cicd.name
  policy = data.aws_iam_policy_document.admin_web_cicd.json
}

resource "aws_secretsmanager_secret" "admin_web_cicd_key" {
  name        = "ai/rorr-infra/${var.env}-admin-web-cicd-key"
  description = "Access key for the RORR admin web CI/CD IAM user"

  tags = {
    Name      = "ai/rorr-infra/${var.env}-admin-web-cicd-key"
    Component = "admin-web"
    Purpose   = "cicd-credentials"
  }
}

resource "aws_secretsmanager_secret_version" "admin_web_cicd_key" {
  secret_id = aws_secretsmanager_secret.admin_web_cicd_key.id
  secret_string = jsonencode({
    aws_access_key_id     = aws_iam_access_key.admin_web_cicd.id
    aws_secret_access_key = aws_iam_access_key.admin_web_cicd.secret
    user_name             = aws_iam_user.admin_web_cicd.name
  })
}
