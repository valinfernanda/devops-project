# =============================================================================
# A budget alert: e-mails when spending reaches 50 % / 80 % of budget_amount, and when
# Azure FORECASTS 100 % for the month. An alert, not a hard stop (the free trial has its
# own spending limit; a pay-as-you-go subscription has none). Explained in docs/08, Step 8.4.
# =============================================================================

resource "azurerm_consumption_budget_subscription" "main" {
  name            = "budget-${var.name}"
  subscription_id = data.azurerm_subscription.current.id
  amount          = var.budget_amount
  time_grain      = "Monthly"

  time_period {
    start_date = formatdate("YYYY-MM-01'T'00:00:00Z", timestamp()) # the 1st of the current month
  }

  notification {
    enabled        = true
    threshold      = 50
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_emails = var.budget_emails
  }

  notification {
    enabled        = true
    threshold      = 80
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_emails = var.budget_emails
  }

  notification {
    enabled        = true
    threshold      = 100
    operator       = "GreaterThan"
    threshold_type = "Forecasted"
    contact_emails = var.budget_emails
  }

  lifecycle {
    # timestamp() changes on every run; the start date only matters at creation.
    ignore_changes = [time_period]
  }
}
