# ---------------------------------------------------------------------------
# IAM user for blog CI/CD (GitHub Actions).
# Permissions: upload and delete blog content, invalidate CloudFront cache.
# Access key stored in Secrets Manager at ai/rorr/{env}/blog-cicd.
# ---------------------------------------------------------------------------

resource "aws_iam_user" "blog_cicd" {
  name = "${local.name_prefix}-blog-cicd"
  path = "/blog/"

  tags = {
    Name      = "${local.name_prefix}-blog-cicd"
    Component = "blog"
    Purpose   = "blog-content-upload"
  }
}

resource "aws_iam_access_key" "blog_cicd" {
  user = aws_iam_user.blog_cicd.name
}

data "aws_iam_policy_document" "blog_cicd" {
  statement {
    sid    = "BlogS3WriteDelete"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:DeleteObject",
    ]
    resources = ["${aws_s3_bucket.blog_content.arn}/*"]
  }

  statement {
    sid       = "BlogS3ReadIndex"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.blog_content.arn}/content/index.json"]
  }

  statement {
    sid       = "BlogS3List"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.blog_content.arn]
  }

  statement {
    sid       = "BlogCloudFrontInvalidate"
    effect    = "Allow"
    actions   = ["cloudfront:CreateInvalidation"]
    resources = [aws_cloudfront_distribution.blog_cdn.arn]
  }
}

resource "aws_iam_user_policy" "blog_cicd" {
  name   = "${local.name_prefix}-blog-cicd"
  user   = aws_iam_user.blog_cicd.name
  policy = data.aws_iam_policy_document.blog_cicd.json
}

resource "aws_secretsmanager_secret" "blog_cicd_key" {
  name        = "ai/rorr/${var.env}/blog-cicd"
  description = "Access key for the blog-cicd IAM user (GitHub Actions blog upload)"

  tags = {
    Name      = "ai/rorr/${var.env}/blog-cicd"
    Component = "blog"
    Purpose   = "blog-cicd-credentials"
  }
}

resource "aws_secretsmanager_secret_version" "blog_cicd_key" {
  secret_id = aws_secretsmanager_secret.blog_cicd_key.id
  secret_string = jsonencode({
    access_key_id              = aws_iam_access_key.blog_cicd.id
    secret_access_key          = aws_iam_access_key.blog_cicd.secret
    cloudfront_distribution_id = aws_cloudfront_distribution.blog_cdn.id
    blog_bucket                = aws_s3_bucket.blog_content.bucket
  })
}
