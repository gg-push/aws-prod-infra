locals {
  dashboard_widgets = [
    {
      title  = "ALB Traffic & Target 5XX"
      stat   = "Sum"
      period = 300
      metrics = [
        ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", module.alb.alb_arn_suffix, { label = "Requests" }],
        ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", module.alb.alb_arn_suffix, { label = "Target 5XX", yAxis = "right" }],
      ]
    },
    {
      title  = "ALB Target Response Time (s)"
      stat   = null
      period = 300
      metrics = [
        ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", module.alb.alb_arn_suffix, { stat = "Average", label = "Avg" }],
        ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", module.alb.alb_arn_suffix, { stat = "p95", label = "p95" }],
      ]
    },
    {
      title  = "ASG Compute CPU (%)"
      stat   = "Average"
      period = 60
      metrics = [
        ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", module.compute.asg_name, { label = "ASG Avg CPU" }],
      ]
    },
    {
      title  = "ASG In-Service Instances"
      stat   = "Average"
      period = 60
      metrics = [
        ["AWS/AutoScaling", "GroupInServiceInstances", "AutoScalingGroupName", module.compute.asg_name, { label = "In-Service" }],
      ]
    },
    {
      title  = "RDS PostgreSQL CPU & Connections"
      stat   = "Average"
      period = 300
      metrics = [
        ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", module.rds.db_instance_id, { label = "CPU (%)" }],
        ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", module.rds.db_instance_id, { label = "Connections", yAxis = "right" }],
      ]
    },
    {
      title  = "RDS Free Storage Space (Bytes)"
      stat   = "Average"
      period = 300
      metrics = [
        ["AWS/RDS", "FreeStorageSpace", "DBInstanceIdentifier", module.rds.db_instance_id, { label = "Free Storage" }],
      ]
    },
  ]
}

resource "aws_cloudwatch_dashboard" "ops" {
  count = var.enable_dashboard ? 1 : 0

  dashboard_name = "${local.name_prefix}-ops"

  dashboard_body = jsonencode({
    widgets = [
      for idx, w in local.dashboard_widgets : {
        type   = "metric"
        x      = (idx % 2) * 12
        y      = floor(idx / 2) * 6
        width  = 12
        height = 6
        properties = merge(
          {
            title   = w.title
            region  = var.aws_region
            period  = w.period
            metrics = w.metrics
          },
          w.stat != null ? { stat = w.stat } : {}
        )
      }
    ]
  })
}
