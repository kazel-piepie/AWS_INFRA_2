# ---------------------------------------------------------------------------
# CloudFront distribution for blog public/ assets (embeds, images).
# Uses *.cloudfront.net default domain (not rorr.club) to isolate embeds
# from the main site security context. OAC restricts to public/ via bucket
# policy. CSP sandbox prevents access to cookies, localStorage, and parent.
# ---------------------------------------------------------------------------

locals {
  blog_csp_frame_ancestors = var.env == "prod" ? (
    "https://rorr.club https://www.rorr.club https://www1.rorr.club https://ai-newprod-app.rorr.club https://ai-prod-app.rorr.club"
    ) : (
    "https://ai-tmp-dev-app.rorr.club https://ai-dev-app.rorr.club"
  )

  blog_csp = "sandbox allow-scripts; default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; font-src data:; connect-src 'none'; form-action 'none'; base-uri 'none'; frame-ancestors ${local.blog_csp_frame_ancestors}"
}

resource "aws_cloudfront_origin_access_control" "blog_content" {
  name                              = "${local.name_prefix}-blog-oac"
  description                       = "OAC for blog content S3 bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_response_headers_policy" "blog_headers" {
  name    = "${local.name_prefix}-blog-headers"
  comment = "Security headers for blog CloudFront"

  security_headers_config {
    content_type_options {
      override = true
    }

    content_security_policy {
      content_security_policy = local.blog_csp
      override                = true
    }
  }
}

resource "aws_cloudfront_distribution" "blog_cdn" {
  enabled         = true
  is_ipv6_enabled = true
  comment         = "Blog public assets CDN (${var.env})"
  price_class     = "PriceClass_All"

  origin {
    domain_name              = aws_s3_bucket.blog_content.bucket_regional_domain_name
    origin_id                = "blog-s3"
    origin_access_control_id = aws_cloudfront_origin_access_control.blog_content.id
  }

  default_cache_behavior {
    allowed_methods            = ["GET", "HEAD"]
    cached_methods             = ["GET", "HEAD"]
    target_origin_id           = "blog-s3"
    viewer_protocol_policy     = "redirect-to-https"
    cache_policy_id            = data.aws_cloudfront_cache_policy.caching_optimized.id
    response_headers_policy_id = aws_cloudfront_response_headers_policy.blog_headers.id
    compress                   = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  tags = {
    Name      = "${local.name_prefix}-blog-cdn"
    Component = "blog"
  }
}
