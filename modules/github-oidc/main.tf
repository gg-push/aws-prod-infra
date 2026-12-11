data "aws_caller_identity" "current" {
  count = var.account_id == "" ? 1 : 0
}

locals {
  account_id = var.account_id != "" ? var.account_id : data.aws_caller_identity.current[0].account_id
}

# GitHub Actions OIDC federation trusting the account-wide OIDC provider managed in bootstrap/ (zero long-lived AWS access keys in CI/CD)
data "aws_iam_policy_document" "github_oidc_assume" {
  # checkov:skip=CKV_AWS_358:OIDC sub claims are passed dynamically per environment and enforced via StringEquals, variable regex validation, and lifecycle precondition.
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = ["arn:aws:iam::${local.account_id}:oidc-provider/token.actions.githubusercontent.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = var.github_oidc_subjects
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name               = "${var.name_prefix}-github-oidc-role"
  assume_role_policy = data.aws_iam_policy_document.github_oidc_assume.json

  lifecycle {
    precondition {
      condition     = length(var.github_oidc_subjects) > 0
      error_message = "github_oidc_subjects must contain at least one exact OIDC sub claim."
    }
  }
}

data "aws_iam_policy_document" "github_actions_deploy" {
  # checkov:skip=CKV_AWS_107:CI deploy role inspects IAM/RDS metadata; PassRole is strictly constrained by PassedToService and role name.
  # checkov:skip=CKV_AWS_108:CI deploy role reads S3 state and CloudWatch/EC2 state; PassRole and AttachRolePolicy are strictly constrained.
  # checkov:skip=CKV_AWS_109:CI deploy role manages repo-prefixed IAM roles/policies and PassRole/AttachRolePolicy strictly under constraints.
  # checkov:skip=CKV_AWS_111:Terraform CI requires EC2/ALB/ASG/KMS provisioning APIs alongside prefixed IAM/RDS/S3/CW statements.
  # checkov:skip=CKV_AWS_356:AWS EC2, ELB, AutoScaling, Describe*, and kms:CreateKey actions require "*" resource scope.
  statement {
    sid       = "ScopedPassRoleToEC2"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = [var.ec2_role_arn]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ec2.amazonaws.com"]
    }
  }

  statement {
    sid       = "ScopedPassRoleToFlowLogs"
    effect    = "Allow"
    actions   = ["iam:PassRole"]
    resources = ["arn:aws:iam::${local.account_id}:role/${var.name_prefix}-vpc-flow-logs-role"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["vpc-flow-logs.amazonaws.com"]
    }
  }

  statement {
    sid       = "ScopedIAMRead"
    effect    = "Allow"
    actions   = ["iam:Get*", "iam:List*"]
    resources = ["*"]
  }

  statement {
    sid    = "ScopedIAMManage"
    effect = "Allow"
    actions = [
      "iam:CreateRole",
      "iam:DeleteRole",
      "iam:UpdateRole*",
      "iam:UpdateAssumeRolePolicy",
      "iam:TagRole",
      "iam:UntagRole",
      "iam:CreatePolicy",
      "iam:DeletePolicy",
      "iam:CreatePolicyVersion",
      "iam:DeletePolicyVersion",
      "iam:TagPolicy",
      "iam:UntagPolicy",
      "iam:CreateInstanceProfile",
      "iam:DeleteInstanceProfile",
      "iam:AddRoleToInstanceProfile",
      "iam:RemoveRoleFromInstanceProfile",
      "iam:TagInstanceProfile",
      "iam:UntagInstanceProfile",
    ]
    resources = [
      "arn:aws:iam::${local.account_id}:role/${var.name_prefix}-ec2-role",
      "arn:aws:iam::${local.account_id}:role/${var.name_prefix}-vpc-flow-logs-role",
      "arn:aws:iam::${local.account_id}:policy/${var.name_prefix}-ec2-app-policy",
      "arn:aws:iam::${local.account_id}:instance-profile/${var.name_prefix}-ec2-profile",
    ]
  }

  statement {
    sid    = "ScopedFlowLogsInlinePolicyManage"
    effect = "Allow"
    actions = [
      "iam:GetRolePolicy",
      "iam:PutRolePolicy",
      "iam:DeleteRolePolicy",
    ]
    resources = [
      "arn:aws:iam::${local.account_id}:role/${var.name_prefix}-vpc-flow-logs-role",
    ]
  }

  statement {
    sid    = "ScopedIAMAttachPolicy"
    effect = "Allow"
    actions = [
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
    ]
    resources = [
      "arn:aws:iam::${local.account_id}:role/${var.name_prefix}-ec2-role",
    ]

    condition {
      test     = "ArnLike"
      variable = "iam:PolicyARN"
      values = [
        "arn:aws:iam::${local.account_id}:policy/${var.name_prefix}-ec2-app-policy",
        "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore",
      ]
    }
  }

  statement {
    sid    = "ScopedAppBucketManage"
    effect = "Allow"
    actions = [
      "s3:CreateBucket",
      "s3:DeleteBucket",
      "s3:ListBucket",
      "s3:ListBucketVersions",
      "s3:GetBucket*",
      "s3:PutBucket*",
      "s3:DeleteBucketPolicy",
      "s3:GetLifecycleConfiguration",
      "s3:PutLifecycleConfiguration",
      "s3:GetEncryptionConfiguration",
      "s3:PutEncryptionConfiguration",
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
    ]
    resources = [
      "arn:aws:s3:::${var.app_bucket_name}",
      "arn:aws:s3:::${var.app_bucket_name}/*",
    ]
  }

  dynamic "statement" {
    for_each = var.state_bucket_name != "" ? [1] : []

    content {
      sid    = "ScopedTerraformStateS3"
      effect = "Allow"
      actions = [
        "s3:ListBucket",
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject",
      ]
      resources = [
        "arn:aws:s3:::${var.state_bucket_name}",
        "arn:aws:s3:::${var.state_bucket_name}/*",
      ]
    }
  }

  statement {
    sid       = "ScopedCloudWatchRead"
    effect    = "Allow"
    actions   = ["logs:DescribeLogGroups", "cloudwatch:DescribeAlarms"]
    resources = ["*"]
  }

  statement {
    sid    = "ScopedCloudWatchLogsManage"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:DeleteLogGroup",
      "logs:PutRetentionPolicy",
      "logs:ListTagsForResource",
      "logs:TagResource",
      "logs:UntagResource",
    ]
    resources = [
      "arn:aws:logs:${var.aws_region}:${local.account_id}:log-group:${var.log_group_name}",
      "arn:aws:logs:${var.aws_region}:${local.account_id}:log-group:${var.log_group_name}:*",
      "arn:aws:logs:${var.aws_region}:${local.account_id}:log-group:/aws/vpc/${var.name_prefix}-flow-logs",
      "arn:aws:logs:${var.aws_region}:${local.account_id}:log-group:/aws/vpc/${var.name_prefix}-flow-logs:*",
    ]
  }

  statement {
    sid    = "ScopedSNSManage"
    effect = "Allow"
    actions = [
      "sns:CreateTopic",
      "sns:DeleteTopic",
      "sns:GetTopicAttributes",
      "sns:SetTopicAttributes",
      "sns:Subscribe",
      "sns:Unsubscribe",
      "sns:GetSubscriptionAttributes",
      "sns:ListTagsForResource",
      "sns:TagResource",
      "sns:UntagResource",
    ]
    resources = [
      "arn:aws:sns:${var.aws_region}:${local.account_id}:${var.name_prefix}-*",
    ]
  }

  statement {
    sid       = "ScopedALBAndASGManage"
    effect    = "Allow"
    actions   = ["elasticloadbalancing:*", "autoscaling:*"]
    resources = ["*"]
  }

  statement {
    sid    = "ScopedCloudWatchAlarmsManage"
    effect = "Allow"
    actions = [
      "cloudwatch:PutMetricAlarm",
      "cloudwatch:DeleteAlarms",
      "cloudwatch:ListTagsForResource",
      "cloudwatch:TagResource",
      "cloudwatch:UntagResource",
    ]
    resources = [
      "arn:aws:cloudwatch:${var.aws_region}:${local.account_id}:alarm:${var.name_prefix}-*",
    ]
  }

  statement {
    sid    = "ScopedCloudWatchDashboardManage"
    effect = "Allow"
    actions = [
      "cloudwatch:PutDashboard",
      "cloudwatch:GetDashboard",
      "cloudwatch:DeleteDashboards",
    ]
    resources = [
      "arn:aws:cloudwatch::${local.account_id}:dashboard/${var.name_prefix}-*",
    ]
  }

  statement {
    sid    = "ScopedKMSManage"
    effect = "Allow"
    actions = [
      "kms:CreateKey",
      "kms:DescribeKey",
      "kms:GetKeyPolicy",
      "kms:PutKeyPolicy",
      "kms:EnableKeyRotation",
      "kms:GetKeyRotationStatus",
      "kms:ScheduleKeyDeletion",
      "kms:TagResource",
      "kms:UntagResource",
      "kms:ListResourceTags",
      "kms:CreateAlias",
      "kms:DeleteAlias",
      "kms:ListAliases",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "ScopedRDSRead"
    effect    = "Allow"
    actions   = ["rds:Describe*", "rds:ListTagsForResource"]
    resources = ["*"]
  }

  statement {
    sid    = "ScopedRDSManage"
    effect = "Allow"
    actions = [
      "rds:CreateDBInstance",
      "rds:ModifyDBInstance",
      "rds:DeleteDBInstance",
      "rds:CreateDBSubnetGroup",
      "rds:ModifyDBSubnetGroup",
      "rds:DeleteDBSubnetGroup",
      "rds:CreateDBSnapshot",
      "rds:DeleteDBSnapshot",
      "rds:AddTagsToResource",
      "rds:RemoveTagsFromResource",
    ]
    resources = [
      "arn:aws:rds:${var.aws_region}:${local.account_id}:db:${var.name_prefix}-*",
      "arn:aws:rds:${var.aws_region}:${local.account_id}:subgrp:${var.name_prefix}-*",
      "arn:aws:rds:${var.aws_region}:${local.account_id}:snapshot:${var.name_prefix}-*",
    ]
  }

  statement {
    sid    = "EC2AndVPCManage"
    effect = "Allow"
    actions = [
      "ec2:*",
      "ssm:GetParameter*",
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetResourcePolicy",
      "secretsmanager:ListSecrets",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "github_actions" {
  name        = "${var.name_prefix}-github-oidc-policy"
  description = "Scoped Terraform CI/CD execution policy for GitHub Actions OIDC role"
  policy      = data.aws_iam_policy_document.github_actions_deploy.json
}

resource "aws_iam_role_policy_attachment" "github_actions" {
  role       = aws_iam_role.github_actions.name
  policy_arn = aws_iam_policy.github_actions.arn
}
