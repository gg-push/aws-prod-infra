# Optional public ALB security group (3-tier chaining: Internet -> alb-sg -> app-sg -> db-sg).
resource "aws_security_group" "alb" {
  count = var.enable_alb ? 1 : 0

  name_prefix = "${var.name_prefix}-alb-sg-"
  description = "Allow HTTP/HTTPS ingress to the public Application Load Balancer"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.name_prefix}-alb-sg"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  # checkov:skip=CKV_AWS_260:Public HTTP:80 ingress on ALB (redirects to HTTPS:443 when acm_certificate_arn is provided).
  for_each = var.enable_alb ? toset(var.allowed_ingress_cidrs) : toset([])

  security_group_id = aws_security_group.alb[0].id
  description       = "HTTP ingress to ALB"
  cidr_ipv4         = each.value
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  for_each = var.enable_alb ? toset(var.allowed_ingress_cidrs) : toset([])

  security_group_id = aws_security_group.alb[0].id
  description       = "HTTPS ingress to ALB"
  cidr_ipv4         = each.value
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  count = var.enable_alb ? 1 : 0

  security_group_id            = aws_security_group.alb[0].id
  description                  = "Forward HTTP traffic from ALB to app security group"
  referenced_security_group_id = aws_security_group.app.id
  from_port                    = 80
  to_port                      = 80
  ip_protocol                  = "tcp"
}

# App tier SG: HTTP only, zero SSH port 22 (shell access uses AWS SSM Session Manager).
resource "aws_security_group" "app" {
  name_prefix = "${var.name_prefix}-app-sg-"
  description = "Allow HTTP ingress to app tier without exposing SSH"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.name_prefix}-app-sg"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "app_http" {
  # checkov:skip=CKV_AWS_260:Staging standalone web ingress on port 80 (prod restricts app-sg port 80 strictly to alb-sg).
  for_each = var.enable_alb ? toset([]) : toset(var.allowed_ingress_cidrs)

  security_group_id = aws_security_group.app.id
  description       = "HTTP ingress"
  cidr_ipv4         = each.value
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "app_http_from_alb" {
  # checkov:skip=CKV_AWS_260:Restricted strictly to referenced alb-sg security group ID (no 0.0.0.0/0 CIDR).
  count = var.enable_alb ? 1 : 0

  security_group_id            = aws_security_group.app.id
  description                  = "HTTP strictly from ALB security group"
  referenced_security_group_id = aws_security_group.alb[0].id
  from_port                    = 80
  to_port                      = 80
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "app_all" {
  security_group_id = aws_security_group.app.id
  description       = "Outbound package/container registry and AWS API traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# Database tier SG: PostgreSQL port 5432 accepted strictly from app_sg (zero public CIDR exposure).
resource "aws_security_group" "db" {
  name_prefix = "${var.name_prefix}-db-sg-"
  description = "Allow PostgreSQL strictly from the application security group"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.name_prefix}-db-sg"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "db_postgres_from_app" {
  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL from app tier"
  referenced_security_group_id = aws_security_group.app.id
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "db_vpc" {
  security_group_id = aws_security_group.db.id
  description       = "Internal VPC egress only"
  cidr_ipv4         = var.vpc_cidr
  ip_protocol       = "-1"
}
