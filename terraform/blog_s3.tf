# ---------------------------------------------------------------------------
# S3 bucket for blog content (private, versioned).
# NoncurrentVersionExpiration 90 days only. No Expiration rule.
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "blog_content" {
  bucket = "${local.name_prefix}-blog-content"

  tags = {
    Name      = "${local.name_prefix}-blog-content"
    Component = "blog"
  }
}

resource "aws_s3_bucket_public_access_block" "blog_content" {
  bucket = aws_s3_bucket.blog_content.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "blog_content" {
  bucket = aws_s3_bucket.blog_content.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "blog_content" {
  bucket = aws_s3_bucket.blog_content.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "blog_content" {
  bucket = aws_s3_bucket.blog_content.id

  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"

    filter {
      prefix = ""
    }

    noncurrent_version_expiration {
      noncurrent_days = 90
    }
  }

  depends_on = [aws_s3_bucket_versioning.blog_content]
}

# ---------------------------------------------------------------------------
# Bucket policy:
#   - CloudFront OAC may read public/* (embeds, images).
#   - Frontend ECS task role may read content/* (index.json + posts).
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "blog_content_bucket" {
  statement {
    sid    = "CloudFrontReadPublic"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.blog_content.arn}/public/*"]
    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.blog_cdn.arn]
    }
  }

  statement {
    sid    = "EcsTaskRoleReadContent"
    effect = "Allow"
    principals {
      type        = "AWS"
      identifiers = [aws_iam_role.frontend_ecs_task.arn]
    }
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.blog_content.arn}/content/*"]
  }
}

resource "aws_s3_bucket_policy" "blog_content" {
  bucket = aws_s3_bucket.blog_content.id
  policy = data.aws_iam_policy_document.blog_content_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.blog_content]
}
