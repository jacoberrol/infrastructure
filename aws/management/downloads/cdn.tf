resource "aws_acm_certificate" "downloads" {
  domain_name       = local.domain
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

# Validation and alias records live here rather than in the zone file: the
# zone file can't express a CloudFront alias, and the DNS stack only manages
# names that appear in the zone file.
resource "aws_route53_record" "validation" {
  for_each = {
    for o in aws_acm_certificate.downloads.domain_validation_options : o.domain_name => o
  }

  zone_id = local.zone_id
  name    = each.value.resource_record_name
  type    = each.value.resource_record_type
  ttl     = 300
  records = [each.value.resource_record_value]
}

resource "aws_acm_certificate_validation" "downloads" {
  certificate_arn         = aws_acm_certificate.downloads.arn
  validation_record_fqdns = [for r in aws_route53_record.validation : r.fqdn]
}

resource "aws_cloudfront_origin_access_control" "downloads" {
  name                              = "oliverj-downloads"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

data "aws_cloudfront_cache_policy" "optimized" {
  name = "Managed-CachingOptimized"
}

resource "aws_cloudfront_distribution" "downloads" {
  enabled         = true
  comment         = "Public downloads (${local.domain})"
  aliases         = [local.domain]
  price_class     = "PriceClass_100"
  is_ipv6_enabled = true
  http_version    = "http2and3"

  origin {
    origin_id                = "s3"
    domain_name              = aws_s3_bucket.downloads.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.downloads.id
  }

  default_cache_behavior {
    target_origin_id       = "s3"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = data.aws_cloudfront_cache_policy.optimized.id
    compress               = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.downloads.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }
}

resource "aws_route53_record" "alias" {
  for_each = toset(["A", "AAAA"])

  zone_id = local.zone_id
  name    = local.domain
  type    = each.value

  alias {
    name                   = aws_cloudfront_distribution.downloads.domain_name
    zone_id                = aws_cloudfront_distribution.downloads.hosted_zone_id
    evaluate_target_health = false
  }
}

output "url" {
  value = "https://${local.domain}/"
}

output "bucket" {
  value = aws_s3_bucket.downloads.bucket
}

output "distribution_id" {
  value = aws_cloudfront_distribution.downloads.id
}
