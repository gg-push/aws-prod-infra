module "state_bucket" {
  source = "../modules/s3-bucket"

  bucket_name       = var.state_bucket_name
  force_destroy     = var.force_destroy
  lifecycle_rule_id = "expire-noncurrent-state-versions"
}

# Account-wide GitHub Actions OIDC provider (one per AWS account; shared across staging & prod).
resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1", "1c58a3a8518e8759bf075b76b750d4f2df264fcd"]
}
