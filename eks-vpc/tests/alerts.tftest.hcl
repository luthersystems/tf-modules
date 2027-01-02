# Pins how the Slack alert route turns on, and that the Chatbot route has no
# webhook secret: a URL that Terraform sets is readable in the state, and
# platform-prod had no alerting because nobody passed one
# (luthersystems/ui-infrastructure#670).

mock_provider "aws" {
  # The provider checks these values even when it is mocked.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
  mock_data "aws_caller_identity" {
    defaults = {
      arn = "arn:aws:sts::123456789012:assumed-role/admin/test"
    }
  }
  # Known at plan time, so the scrape configuration can be read in a plan.
  override_resource {
    target          = aws_prometheus_workspace.k8s
    override_during = plan
    values = {
      id                  = "ws-test"
      arn                 = "arn:aws:aps:us-west-2:123456789012:workspace/ws-test"
      prometheus_endpoint = "https://aps.example.com/workspaces/ws-test/"
    }
  }
  override_resource {
    target          = aws_eks_cluster.app
    override_during = plan
    values = {
      arn                   = "arn:aws:eks:us-west-2:123456789012:cluster/test"
      certificate_authority = [{ data = "dGVzdA==" }]
      identity              = [{ oidc = [{ issuer = "https://oidc.example.com/id/TEST" }] }]
    }
  }
}
mock_provider "aws" {
  alias = "us-east-1"
}
mock_provider "external" {}
mock_provider "local" {}
mock_provider "null" {}
mock_provider "random" {}
mock_provider "archive" {}
mock_provider "tls" {}
mock_provider "time" {}

variables {
  aws_account_id         = "123456789012"
  luther_env             = "env"
  luther_project         = "project"
  volumes_aws_kms_key_id = "1234abcd-12ab-44cd-86ef-1234567890ab"
  aws_kms_key_arns       = ["arn:aws:kms:us-west-2:123456789012:key/1234abcd-12ab-44cd-86ef-1234567890ab"]
  monitoring             = true
}

run "off_by_default" {
  command = plan

  # Only the monitoring resources: a mock cannot fill the EKS cluster's
  # kubernetes_network_config block, which the worker user data reads.
  plan_options {
    target = [
      aws_prometheus_scraper.k8s,
      aws_prometheus_rule_group_namespace.alert_rules,
      aws_prometheus_alert_manager_definition.alerts,
      aws_secretsmanager_secret_version.slack_alerts_web_hook_url_secret,
      module.slack_sns_alert_lambda,
    ]
  }

  assert {
    condition     = length(aws_prometheus_scraper.k8s) == 1
    error_message = "a new ref must not remove the managed collector of an existing caller"
  }

  assert {
    condition     = length(module.slack_sns_alert_lambda) == 0 && length(aws_secretsmanager_secret.slack_alerts_web_hook_url) == 0
    error_message = "monitoring alone must not create the alert route"
  }
}

run "url_passed_in" {
  command = plan

  # Only the monitoring resources: a mock cannot fill the EKS cluster's
  # kubernetes_network_config block, which the worker user data reads.
  plan_options {
    target = [
      aws_prometheus_scraper.k8s,
      aws_prometheus_rule_group_namespace.alert_rules,
      aws_prometheus_alert_manager_definition.alerts,
      aws_secretsmanager_secret_version.slack_alerts_web_hook_url_secret,
      module.slack_sns_alert_lambda,
    ]
  }

  variables {
    slack_alerts_web_hook_url_secret = "https://hooks.example.com/test"
  }

  assert {
    condition     = length(module.slack_sns_alert_lambda) == 1 && length(aws_secretsmanager_secret_version.slack_alerts_web_hook_url_secret) == 1
    error_message = "a passed-in URL must still turn the route on and store the URL"
  }
}

run "chatbot" {
  command = plan

  # Only the monitoring resources: a mock cannot fill the EKS cluster's
  # kubernetes_network_config block, which the worker user data reads.
  plan_options {
    target = [
      aws_prometheus_scraper.k8s,
      aws_prometheus_rule_group_namespace.alert_rules,
      aws_prometheus_alert_manager_definition.alerts,
      aws_secretsmanager_secret_version.slack_alerts_web_hook_url_secret,
      module.slack_sns_alert_lambda,
    ]
  }

  variables {
    slack_alerts_chatbot_topic_arn = "arn:aws:sns:us-west-2:210987654321:alerts"
    alert_rules                    = "groups: []"
  }

  assert {
    condition     = length(module.slack_sns_alert_lambda) == 1 && length(aws_prometheus_alert_manager_definition.alerts) == 1
    error_message = "a Chatbot topic must create the route"
  }

  assert {
    condition     = length(aws_secretsmanager_secret.slack_alerts_web_hook_url) == 0 && length(aws_secretsmanager_secret_version.slack_alerts_web_hook_url_secret) == 0
    error_message = "the Chatbot route must not create a webhook secret"
  }

  assert {
    condition     = aws_prometheus_rule_group_namespace.alert_rules[0].data == "groups: []"
    error_message = "the caller's rules must replace the defaults"
  }
}

run "chatbot_without_rules" {
  command = plan

  # Only the monitoring resources: a mock cannot fill the EKS cluster's
  # kubernetes_network_config block, which the worker user data reads.
  plan_options {
    target = [
      aws_prometheus_scraper.k8s,
      aws_prometheus_rule_group_namespace.alert_rules,
      aws_prometheus_alert_manager_definition.alerts,
      aws_secretsmanager_secret_version.slack_alerts_web_hook_url_secret,
      module.slack_sns_alert_lambda,
    ]
  }

  variables {
    slack_alerts_chatbot_topic_arn = "arn:aws:sns:us-west-2:210987654321:alerts"
  }

  expect_failures = [aws_prometheus_rule_group_namespace.alert_rules]
}

run "node_metrics_off" {
  command = plan

  # Only the monitoring resources: a mock cannot fill the EKS cluster's
  # kubernetes_network_config block, which the worker user data reads.
  plan_options {
    target = [
      aws_prometheus_scraper.k8s,
      aws_prometheus_rule_group_namespace.alert_rules,
      aws_prometheus_alert_manager_definition.alerts,
      aws_secretsmanager_secret_version.slack_alerts_web_hook_url_secret,
      module.slack_sns_alert_lambda,
    ]
  }

  assert {
    condition     = !contains([for j in yamldecode(aws_prometheus_scraper.k8s[0].scrape_configuration).scrape_configs : j.job_name], "kubelet")
    error_message = "a ref bump must not change what an existing caller collects and pays for"
  }
}

run "node_metrics_on" {
  command = plan

  # Only the monitoring resources: a mock cannot fill the EKS cluster's
  # kubernetes_network_config block, which the worker user data reads.
  plan_options {
    target = [
      aws_prometheus_scraper.k8s,
      aws_prometheus_rule_group_namespace.alert_rules,
      aws_prometheus_alert_manager_definition.alerts,
      aws_secretsmanager_secret_version.slack_alerts_web_hook_url_secret,
      module.slack_sns_alert_lambda,
    ]
  }

  variables {
    prom_node_metrics = true
  }

  assert {
    condition     = contains([for j in yamldecode(aws_prometheus_scraper.k8s[0].scrape_configuration).scrape_configs : j.job_name], "kubelet")
    error_message = "prom_node_metrics must collect the kubelet's volume metrics"
  }

  # The old cadvisor rules ended in a drop of everything, which removed the
  # metrics the keep rule before it had just kept.
  assert {
    condition = one([
      for j in yamldecode(aws_prometheus_scraper.k8s[0].scrape_configuration).scrape_configs :
      [for r in j.metric_relabel_configs : r.action] if j.job_name == "cadvisor"
    ]) == ["keep"]
    error_message = "cadvisor must keep the node metrics and not drop them again"
  }
}

# A cluster that runs its own collector: no managed one and its hourly fee,
# but still the workspace, the rules and the role the own collector writes as.
run "own_collector" {
  command = plan

  plan_options {
    target = [
      aws_prometheus_scraper.k8s,
      aws_prometheus_rule_group_namespace.alert_rules,
      module.prometheus_service_account_iam_role,
    ]
  }

  variables {
    prom_managed_scraper             = false
    slack_alerts_web_hook_url_secret = "https://hooks.example.com/test"
  }

  assert {
    condition     = length(aws_prometheus_scraper.k8s) == 0
    error_message = "prom_managed_scraper = false must remove the managed collector"
  }

  assert {
    condition     = length(aws_prometheus_workspace.k8s) == 1 && length(aws_prometheus_rule_group_namespace.alert_rules) == 1 && length(module.prometheus_service_account_iam_role) == 1
    error_message = "the workspace, the alert rules and the collector's IAM role must stay"
  }
}
