mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  state_bucket_name = "test-tfstate-bucket"
}

run "bootstrap_defaults" {
  command = plan

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 1 && length(aws_budgets_budget.monthly_cost) == 0
    error_message = "Bootstrap defaults must provision the GitHub OIDC provider and omit AWS Budget when email is empty."
  }
}

run "bootstrap_with_budget_guardrail" {
  command = plan

  variables {
    budget_alert_email = "ops@example.com"
  }

  assert {
    condition = (
      length(aws_budgets_budget.monthly_cost) == 1 &&
      aws_budgets_budget.monthly_cost[0].limit_amount == "5" &&
      length(aws_budgets_budget.monthly_cost[0].notification) == 2
    )
    error_message = "Setting budget_alert_email must create a $5/mo AWS Budget with ACTUAL 80% and FORECASTED 100% notifications."
  }
}
