mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  bucket_name = "test-hardened-bucket"
}

run "s3_bucket_hardened_defaults" {
  command = plan

  assert {
    condition     = aws_s3_bucket.this.force_destroy == false
    error_message = "Bucket force_destroy must default to false."
  }

  assert {
    condition = (
      aws_s3_bucket_public_access_block.this.block_public_acls == true &&
      aws_s3_bucket_public_access_block.this.block_public_policy == true &&
      aws_s3_bucket_public_access_block.this.ignore_public_acls == true &&
      aws_s3_bucket_public_access_block.this.restrict_public_buckets == true
    )
    error_message = "Bucket must block all public access."
  }

  assert {
    condition     = aws_s3_bucket_versioning.this.versioning_configuration[0].status == "Enabled"
    error_message = "Bucket versioning must be enabled."
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256"
    error_message = "Bucket encryption must use AES256."
  }

  assert {
    condition     = one(one(aws_s3_bucket_lifecycle_configuration.this.rule).noncurrent_version_expiration).noncurrent_days == 90
    error_message = "Noncurrent versions must expire after 90 days by default."
  }

  assert {
    condition     = data.aws_iam_policy_document.tls_only.statement[0].sid == "DenyInsecureTransport"
    error_message = "Bucket policy document must enforce DenyInsecureTransport."
  }
}

run "s3_bucket_custom_lifecycle" {
  command = plan

  variables {
    force_destroy                      = true
    noncurrent_version_expiration_days = 30
    lifecycle_rule_id                  = "expire-noncurrent-assets"
  }

  assert {
    condition = (
      aws_s3_bucket.this.force_destroy == true &&
      one(aws_s3_bucket_lifecycle_configuration.this.rule).id == "expire-noncurrent-assets" &&
      one(one(aws_s3_bucket_lifecycle_configuration.this.rule).noncurrent_version_expiration).noncurrent_days == 30
    )
    error_message = "Custom force_destroy and lifecycle configuration must propagate cleanly."
  }
}
