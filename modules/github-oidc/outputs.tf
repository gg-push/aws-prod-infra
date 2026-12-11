output "role_arn" {
  description = "ARN of the GitHub Actions OIDC deploy role."
  value       = aws_iam_role.github_actions.arn
}

output "role_name" {
  description = "Name of the GitHub Actions OIDC deploy role."
  value       = aws_iam_role.github_actions.name
}
