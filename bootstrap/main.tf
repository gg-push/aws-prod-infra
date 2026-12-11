module "state_bucket" {
  source = "../modules/s3-bucket"

  bucket_name   = var.state_bucket_name
  force_destroy = var.force_destroy
}

# Account-wide GitHub Actions OIDC provider (one per AWS account; shared across staging & prod).
resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}
