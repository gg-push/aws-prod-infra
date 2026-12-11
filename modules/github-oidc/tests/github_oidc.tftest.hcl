mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  name_prefix          = "test-iam"
  aws_region           = "us-east-1"
  account_id           = "123456789012"
  ec2_role_arn         = "arn:aws:iam::123456789012:role/test-iam-ec2-role"
  app_bucket_name      = "test-iam-assets"
  log_group_name       = "/aws/ec2/test-iam"
  state_bucket_name    = "test-tfstate-bucket"
  github_oidc_subjects = ["repo:owner/repo:environment:prod"]
}

run "oidc_trust_and_scoped_deploy_policy" {
  command = plan

  assert {
    condition = (
      tolist(one(data.aws_iam_policy_document.github_oidc_assume.statement[0].principals).identifiers) == tolist(["arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"]) &&
      one([for c in data.aws_iam_policy_document.github_oidc_assume.statement[0].condition : c if c.variable == "token.actions.githubusercontent.com:sub"]).test == "StringEquals" &&
      tolist(one([for c in data.aws_iam_policy_document.github_oidc_assume.statement[0].condition : c if c.variable == "token.actions.githubusercontent.com:sub"]).values) == tolist(["repo:owner/repo:environment:prod"])
    )
    error_message = "OIDC trust policy must constrain sub via StringEquals to the configured subject."
  }

  assert {
    condition = (
      tolist(one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedAppBucketManage"]).actions) == tolist(["s3:*"]) &&
      contains(one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedAppBucketManage"]).resources, "arn:aws:s3:::test-iam-assets") &&
      contains(one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedAppBucketManage"]).resources, "arn:aws:s3:::test-iam-assets/*")
    )
    error_message = "ScopedAppBucketManage must allow s3:* strictly on the application assets bucket and its objects."
  }

  assert {
    condition = (
      !contains(one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedIAMManage"]).resources, "arn:aws:iam::123456789012:role/test-iam-*") &&
      !contains(one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedIAMManage"]).resources, "arn:aws:iam::123456789012:policy/test-iam-*") &&
      !contains(one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedIAMManage"]).resources, "arn:aws:iam::123456789012:role/test-iam-github-oidc-role") &&
      !contains(one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedIAMManage"]).resources, "arn:aws:iam::123456789012:policy/test-iam-github-oidc-policy")
    )
    error_message = "ScopedIAMManage must not allow wildcard prefix writes or self-modification of the GitHub OIDC deploy role/policy."
  }

  assert {
    condition = (
      tolist(one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedIAMAttachPolicy"]).resources) == tolist(["arn:aws:iam::123456789012:role/test-iam-ec2-role"]) &&
      !contains(one([for c in one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedIAMAttachPolicy"]).condition : c if c.variable == "iam:PolicyARN"]).values, "arn:aws:iam::123456789012:policy/test-iam-*") &&
      tolist(one([for s in data.aws_iam_policy_document.github_actions_deploy.statement : s if s.sid == "ScopedFlowLogsInlinePolicyManage"]).resources) == tolist(["arn:aws:iam::123456789012:role/test-iam-vpc-flow-logs-role"])
    )
    error_message = "AttachRolePolicy must target only ec2-role and inline role policy writes must target only vpc-flow-logs-role."
  }
}

run "oidc_rejects_wildcard_subject" {
  command = plan

  variables {
    github_oidc_subjects = ["repo:owner/*"]
  }

  expect_failures = [
    var.github_oidc_subjects,
  ]
}
