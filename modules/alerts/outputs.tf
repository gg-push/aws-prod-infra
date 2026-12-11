output "topic_arn" {
  description = "ARN of the encrypted SNS alerts topic."
  value       = aws_sns_topic.alerts.arn
}
