# Pins the class of the control-plane log group. A wrong class either doubles
# the price of the audit logs or, because AWS cannot change a class in place,
# deletes them.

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
}

run "standard_by_default" {
  command = plan

  plan_options {
    target = [aws_cloudwatch_log_group.eks_cluster]
  }

  assert {
    condition     = aws_cloudwatch_log_group.eks_cluster.log_group_class == "STANDARD"
    error_message = "a ref bump must not change the class, and so delete the logs, of an existing caller"
  }
}

run "class_reaches_the_group_and_its_trigger" {
  command = plan

  plan_options {
    target = [aws_cloudwatch_log_group.eks_cluster]
  }

  variables {
    eks_cluster_log_group_class = "INFREQUENT_ACCESS"
  }

  assert {
    condition     = aws_cloudwatch_log_group.eks_cluster.log_group_class == "INFREQUENT_ACCESS"
    error_message = "a new group must get the class the caller asked for"
  }

  # The group ignores its own class, so only the trigger can change it later.
  assert {
    condition     = terraform_data.eks_cluster_log_group_class.input == "INFREQUENT_ACCESS"
    error_message = "the replace trigger must follow the variable"
  }
}

run "new_class_name_refused" {
  command = plan

  plan_options {
    target = [aws_cloudwatch_log_group.eks_cluster]
  }

  variables {
    eks_cluster_log_group_class = "ESSENTIALS"
  }

  expect_failures = [var.eks_cluster_log_group_class]
}
