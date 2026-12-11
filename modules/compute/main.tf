data "aws_ami" "al2023" {
  count = var.ami_id == "" ? 1 : 0

  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  ami_id = var.ami_id != "" ? var.ami_id : data.aws_ami.al2023[0].id
  user_data_rendered = templatefile("${path.module}/user_data.sh.tftpl", {
    environment             = var.environment
    name_prefix             = var.name_prefix
    db_endpoint             = var.db_endpoint
    log_group_name          = var.log_group_name
    enable_cloudwatch_agent = var.enable_cloudwatch_agent ? "true" : "false"
  })
}

resource "aws_instance" "app" {
  # checkov:skip=CKV_AWS_126:Detailed 1-min monitoring is enabled on prod ASG; omitted on standalone Free Tier staging EC2.
  count = var.enable_asg ? 0 : 1

  ami                         = local.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [var.app_security_group_id]
  iam_instance_profile        = var.iam_instance_profile_name
  associate_public_ip_address = var.associate_public_ip
  monitoring                  = var.enable_detailed_monitoring
  user_data_replace_on_change = true
  user_data                   = local.user_data_rendered

  # Security hardening: enforce IMDSv2 to mitigate SSRF metadata credential theft
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
    volume_size = var.root_volume_size
  }

  tags = {
    Name = "${var.name_prefix}-web"
  }

  # Intentional AMI upgrades should set var.ami_id explicitly or use terraform apply -replace.
  lifecycle {
    ignore_changes = [ami]

    precondition {
      condition     = var.subnet_id != ""
      error_message = "subnet_id is required when enable_asg is false."
    }
  }
}
