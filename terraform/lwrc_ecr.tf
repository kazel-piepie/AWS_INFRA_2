# ---------------------------------------------------------------------------
# LwRC+ compute ECR repository (Phase B).
# Separate from rorr-lol-backend: Python image built from python/lwrc-compute.
# Lifecycle: env/latest tags are never expired; env-sha tags keep the last 10
# for rollback. Matches the convention in lol_backend_ecr.tf.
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
        description  = "Protect env and latest tags from expiry"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["develop", "staging", "prod", "latest"]
          countType     = "imageCountMoreThan"
          countNumber   = 9999
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep last 10 env-sha rollback images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 10
        }
        action = { type = "expire" }
      },
    ]
  })
}
