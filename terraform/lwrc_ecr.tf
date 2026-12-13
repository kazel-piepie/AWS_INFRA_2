# ---------------------------------------------------------------------------
# LwRC+ compute ECR repository (Phase B).
# Separate from rorr-lol-backend: Python image built from python/lwrc-compute.
# Lifecycle:
#   Rule 1 — exact-match protect: develop, prod, latest tags never expired.
#             tagPatternList (not tagPrefixList) so env-sha rollback tags are
#             NOT protected here and fall through to rule 2.
#   Rule 2 — keep last 10 env-sha rollback images, expire the rest.
# ---------------------------------------------------------------------------

resource "aws_ecr_repository" "lwrc_compute" {
  name                 = "rorr-lol-lwrc-compute"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name      = "rorr-lol-lwrc-compute"
    Component = "lwrc"
  }
}

resource "aws_ecr_lifecycle_policy" "lwrc_compute" {
  repository = aws_ecr_repository.lwrc_compute.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep last 10 env-sha rollback images"
        selection = {
          tagStatus      = "tagged"
          tagPatternList = ["*-*"]
          countType      = "imageCountMoreThan"
          countNumber    = 10
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Expire untagged images after 1 day"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }
        action = { type = "expire" }
      },
    ]
  })
}
