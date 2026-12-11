mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
      arn        = "arn:aws:iam::123456789012:root"
      user_id    = "AIDAMOCKUSERID"
    }
  }

  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  name_prefix     = "test-iam"
  aws_region      = "us-east-1"
  app_bucket_name = "test-iam-assets"
  log_group_name  = "/aws/ec2/test-iam"
}

run "iam_prod_ec2_and_rds_auth" {
  command = plan

  variables {
    enable_rds_secret_access = true
    db_secret_arn            = "arn:aws:secretsmanager:us-east-1:123456789012:secret:rds-test"
    enable_rds_iam_auth      = true
    db_resource_id           = "db-ABCDEF123456"
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.ssm_core) == 1
    error_message = "Prod IAM must attach AmazonSSMManagedInstanceCore to the EC2 role."
  }

  assert {
    condition = (
      contains([for s in data.aws_iam_policy_document.ec2_app.statement : s.sid], "ScopedRDSSecretRead") &&
      contains([for s in data.aws_iam_policy_document.ec2_app.statement : s.sid], "ScopedRDSIAMConnect")
    )
    error_message = "EC2 app policy must include scoped RDS Secrets Manager and IAM auth statements when enabled."
  }
}

run "iam_local_floci_minimal" {
  command = plan

  variables {
    attach_managed_ssm_policy = false
    enable_rds_secret_access  = false
    enable_rds_iam_auth       = false
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.ssm_core) == 0
    error_message = "Minimal Floci IAM must omit optional SSM attachment when disabled."
  }

  assert {
    condition = (
      !contains([for s in data.aws_iam_policy_document.ec2_app.statement : s.sid], "ScopedRDSSecretRead") &&
      !contains([for s in data.aws_iam_policy_document.ec2_app.statement : s.sid], "ScopedRDSIAMConnect")
    )
    error_message = "EC2 app policy must omit RDS secret and IAM auth statements when disabled."
  }
}
