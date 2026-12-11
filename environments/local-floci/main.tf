locals {
  aws_region      = "us-east-1"
  project_name    = "aws-prod-infra"
  environment     = "local-floci"
  name_prefix     = "${local.project_name}-${local.environment}"
  app_bucket_name = "${local.name_prefix}-assets-local"
  log_group_name  = "/aws/ec2/${local.name_prefix}"
}

module "vpc" {
  source = "../../modules/vpc"

  name_prefix             = local.name_prefix
  vpc_cidr                = "10.10.0.0/16"
  availability_zones      = ["us-east-1a", "us-east-1b"]
  enable_nat_gateway      = false
  map_public_ip_on_launch = true
  allowed_ingress_cidrs   = ["0.0.0.0/0"]
}

module "iam" {
  source = "../../modules/iam"

  name_prefix               = local.name_prefix
  aws_region                = local.aws_region
  account_id                = "000000000000"
  app_bucket_name           = local.app_bucket_name
  log_group_name            = local.log_group_name
  attach_managed_ssm_policy = false
}

module "alerts" {
  source = "../../modules/alerts"

  name_prefix           = local.name_prefix
  account_id            = "000000000000"
  enable_kms_encryption = false
}

module "rds" {
  source = "../../modules/rds"

  name_prefix             = local.name_prefix
  private_subnet_ids      = module.vpc.private_subnet_ids
  db_security_group_id    = module.vpc.db_security_group_id
  engine_version          = "16.4"
  instance_class          = "db.t3.micro"
  allocated_storage       = 20
  db_name                 = "appdb"
  db_username             = "appadmin"
  db_password             = var.db_password
  multi_az                = false
  backup_retention_period = 1
  deletion_protection     = false
  skip_final_snapshot     = true
}

module "assets_bucket" {
  source = "../../modules/s3-bucket"

  bucket_name   = local.app_bucket_name
  force_destroy = true
}

module "compute" {
  source = "../../modules/compute"

  name_prefix               = local.name_prefix
  environment               = local.environment
  ami_id                    = "ami-0c55b159cbfafe1f0"
  instance_type             = "t3.micro"
  subnet_ids                = [module.vpc.public_subnet_ids[0]]
  associate_public_ip       = true
  app_security_group_id     = module.vpc.app_security_group_id
  iam_instance_profile_name = module.iam.ec2_instance_profile_name
  log_group_name            = local.log_group_name
  log_retention_days        = 7
  alarm_actions             = [module.alerts.topic_arn]
  enable_cloudwatch_agent   = false
}
