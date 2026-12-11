resource "aws_cloudwatch_log_group" "app" {
  name              = var.log_group_name
  retention_in_days = var.log_retention_days
}

resource "aws_cloudwatch_metric_alarm" "high_cpu" {
  alarm_name          = "${var.name_prefix}-ec2-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 300
  statistic           = "Average"
  threshold           = 80
  alarm_description   = "Triggers when compute CPU utilization exceeds 80% for 10 minutes"
  alarm_actions       = var.alarm_actions
  ok_actions          = var.alarm_actions

  dimensions = var.enable_asg ? {
    AutoScalingGroupName = aws_autoscaling_group.app[0].name
    } : {
    InstanceId = aws_instance.app[0].id
  }
}

resource "aws_cloudwatch_metric_alarm" "status_check_failed" {
  count = var.enable_asg ? 0 : 1

  alarm_name          = "${var.name_prefix}-ec2-status-check"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "StatusCheckFailed"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Maximum"
  threshold           = 0
  alarm_description   = "Triggers when EC2 instance status check fails for 2 minutes"
  alarm_actions       = var.alarm_actions
  ok_actions          = var.alarm_actions

  dimensions = {
    InstanceId = aws_instance.app[0].id
  }
}
