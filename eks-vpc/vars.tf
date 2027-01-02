variable "luther_project" {
  type = string
}

variable "luther_env" {
  type = string
}

variable "org_name" {
  type    = string
  default = "" # in the main project this is all luther org
}

variable "component" {
  type    = string
  default = "main"
}

variable "kubernetes_version" {
  type    = string
  default = "1.23"
}

variable "allow_kubernetes_version_rollback" {
  description = "Explicit override to allow an intentional rollback to a lower Kubernetes version."
  type        = bool
  default     = false
}

variable "worker_instance_type" {
  type    = string
  default = "m6i.large"
}

# Extra instance types a spot managed node group may launch, besides
# worker_instance_type. EKS then picks the type with the most spot capacity
# (capacity-optimized), so one type running out of spot capacity in an AZ no
# longer leaves the group with no node. Every type must have the same CPU
# architecture as worker_instance_type, because the group uses one AMI.
# Needs managed nodes and spot_price; empty (the default) changes nothing.
variable "worker_spot_instance_types" {
  type    = list(string)
  default = []
}

variable "human_domain" {
  type    = string
  default = ""
}

variable "use_bastion" {
  type    = bool
  default = false
}

variable "bastion_ssh_port" {
  type    = number
  default = 2222
}

variable "bastion_ami" {
  type    = string
  default = ""
}

variable "bastion_aws_instance_type" {
  type    = string
  default = "t2.small"
}

variable "aws_kms_key_arns" {
  type = list(string)
}

variable "root_volume_size_gb" {
  type    = number
  default = 30
}

variable "volumes_aws_kms_key_id" {
  type = string
}

variable "aws_cloudwatch_log_subscription_filter_lambda_arn" {
  type        = string
  description = "A common lambda function that forwards important log messages to alert devs (e.g. via slack)"
  default     = ""
}

variable "aws_cloudwatch_alarm_actions_enabled" {
  type    = string
  default = "true"
}

variable "aws_cloudwatch_retention_days" {
  type    = number
  default = 90
}

variable "aws_autorecovery_sns_arn" {
  type    = string
  default = ""
}

variable "common_static_s3_bucket_arn" {
  type    = string
  default = "arn:aws:s3:::luther-common-ln-common-static-s3-b5oc"
}

variable "common_external_s3_bucket_arn" {
  type    = string
  default = "arn:aws:s3:::luther-common-ln-common-external-s3-44lp"
}

variable "storage_s3_bucket_arn" {
  type    = string
  default = ""
}

# To access all keys in the bucket pass the list ["*"]
variable "storage_s3_key_prefixes" {
  type    = list(string)
  default = []
}

variable "autoscaling_desired" {
  type    = number
  default = 3
}

variable "worker_asg_target_group_arns" {
  type    = list(string)
  default = []
}

variable "public_api" {
  type    = bool
  default = false
}

variable "public_access_cidrs" {
  description = "CIDR blocks allowed to reach the EKS public API endpoint. Used only when public_api is true. The default allows any address, which is what AWS reports for an unrestricted endpoint, so callers that do not set it see no change."
  type        = list(string)
  default     = ["0.0.0.0/0"]

  validation {
    condition     = length(var.public_access_cidrs) > 0 && alltrue([for c in var.public_access_cidrs : can(cidrhost(c, 0))])
    error_message = "public_access_cidrs must be a non-empty list of valid CIDR blocks, such as \"203.0.113.0/24\"."
  }
}

variable "spot_price" {
  type    = string
  default = ""
}

variable "disable_s3_node_role" {
  type    = bool
  default = false
}

variable "disable_alb_node_role" {
  type    = bool
  default = true
}

variable "disable_cni_node_role" {
  type    = bool
  default = true
}

variable "disable_csi_node_role" {
  type    = bool
  default = true
}

variable "kubeproxy_addon" {
  type    = bool
  default = true
}

variable "cni_addon" {
  type    = bool
  default = true
}

# Enforce Kubernetes NetworkPolicy objects with the VPC CNI's network policy
# agent. Needs cni_addon. true turns enforcement on, which makes every
# existing NetworkPolicy in the cluster take effect. false turns it off; use
# false, not null, to turn it off after it was on. null (the default) leaves
# the addon's configuration unchanged.
variable "cni_enable_network_policy" {
  type    = bool
  default = null
}

variable "csi_addon" {
  type    = bool
  default = true
}

variable "coredns_addon" {
  type    = bool
  default = true
}

variable "managed_nodes" {
  type    = bool
  default = true
}

# See: https://marcincuber.medium.com/amazon-eks-upgrade-journey-from-1-33-to-1-34-of-wind-will-o-waw-899ccca8f07e
# for versions

# https://github.com/aws/amazon-vpc-cni-k8s/releases
variable "cni_addon_version" {
  type = map(string)
  default = {
    "1.21" = "v1.9.3-eksbuild.1"
    "1.22" = "v1.10.2-eksbuild.1"
    "1.23" = "v1.11.2-eksbuild.1"
    "1.24" = "v1.11.4-eksbuild.1"
    "1.25" = "v1.12.2-eksbuild.1"
    "1.26" = "v1.17.1-eksbuild.1"
    "1.27" = "v1.17.1-eksbuild.1"
    "1.28" = "v1.17.1-eksbuild.1"
    "1.29" = "v1.18.2-eksbuild.1"
    "1.30" = "v1.18.3-eksbuild.1"
    "1.31" = "v1.18.3-eksbuild.3"
    "1.32" = "v1.19.2-eksbuild.1"
    "1.33" = "v1.19.5-eksbuild.3"
    "1.34" = "v1.20.3-eksbuild.1"
    "1.35" = "v1.22.4-eksbuild.3"
  }
}

# https://github.com/kubernetes-sigs/aws-ebs-csi-driver/blob/master/CHANGELOG.md
variable "csi_addon_version" {
  type = map(string)
  default = {
    "1.21" = ""
    "1.22" = "v1.5.2-eksbuild.1"
    "1.23" = "v1.10.0-eksbuild.1"
    "1.24" = "v1.13.0-eksbuild.1"
    "1.25" = "v1.28.0-eksbuild.1"
    "1.26" = "v1.28.0-eksbuild.1"
    "1.27" = "v1.28.0-eksbuild.1"
    "1.28" = "v1.28.0-eksbuild.1"
    "1.29" = "v1.31.0-eksbuild.1"
    "1.30" = "v1.31.0-eksbuild.1"
    "1.31" = "v1.35.0-eksbuild.1"
    "1.32" = "v1.45.0-eksbuild.2"
    "1.33" = "v1.45.0-eksbuild.2"
    "1.34" = "v1.48.0-eksbuild.2"
    "1.35" = "v1.66.0-eksbuild.1"
  }
}

variable "kubeproxy_addon_version" {
  type = map(string)
  default = {
    "1.21" = "v1.21.2-eksbuild.2"
    "1.22" = "v1.22.6-eksbuild.1"
    "1.23" = "v1.23.7-eksbuild.1"
    "1.24" = "v1.24.7-eksbuild.2"
    "1.25" = "v1.25.6-eksbuild.1"
    "1.26" = "v1.26.13-eksbuild.2"
    "1.27" = "v1.27.1-eksbuild.1"
    "1.28" = "v1.28.1-eksbuild.1"
    "1.29" = "v1.29.0-eksbuild.2"
    "1.30" = "v1.30.0-eksbuild.3"
    "1.31" = "v1.31.0-eksbuild.5"
    "1.32" = "v1.32.0-eksbuild.2"
    "1.33" = "v1.33.0-eksbuild.2"
    "1.34" = "v1.34.0-eksbuild.4"
    "1.35" = "v1.35.3-eksbuild.29"
  }
}

variable "coredns_addon_version" {
  type = map(string)
  default = {
    "1.21" = "v1.8.4-eksbuild.1"
    "1.22" = "v1.8.7-eksbuild.1"
    "1.23" = "v1.8.7-eksbuild.2"
    "1.24" = "v1.8.7-eksbuild.3"
    "1.25" = "v1.9.3-eksbuild.2"
    "1.26" = "v1.9.3-eksbuild.11"
    "1.27" = "v1.10.1-eksbuild.1"
    "1.28" = "v1.10.1-eksbuild.4"
    "1.29" = "v1.11.1-eksbuild.4"
    "1.30" = "v1.11.1-eksbuild.9"
    "1.31" = "v1.11.3-eksbuild.1"
    "1.32" = "v1.11.4-eksbuild.2"
    "1.33" = "v1.12.1-eksbuild.2"
    "1.34" = "v1.12.4-eksbuild.1"
    "1.35" = "v1.13.2-eksbuild.31"
  }
}

variable "public_worker_ip" {
  type    = bool
  default = true
}

#
# Helper to upgrade from 1.21 to 1.23
#
variable "k8s1_21to1_23_upgrade_step" {
  type    = number
  default = 0
}

variable "monitoring" {
  type    = bool
  default = false
}

variable "logs" {
  type    = bool
  default = true
}

variable "grafana_saml_admin_role_values" {
  type    = list(string)
  default = []
}

variable "grafana_saml_role_assertion" {
  type    = string
  default = ""
}

variable "grafana_saml_metadata_xml" {
  type    = string
  default = ""
}

variable "preserve_coredns" {
  type    = bool
  default = false
}

variable "slack_alerts_web_hook_url_secret" {
  type    = string
  default = ""
}

variable "alert_rules" {
  description = "Prometheus rules file (YAML) for the alerts. Empty uses the default rules in monitoring.tf, which need a node exporter and a metrics page on every pod. Required with slack_alerts_chatbot_topic_arn."
  type        = string
  default     = ""
}

variable "awslogs_driver" {
  type    = bool
  default = true
}

variable "data_volume_space_threshold" {
  description = "Threshold for triggering data volume space alerts, represented as a fraction of 1"
  type        = number
  default     = 0.2
}

variable "root_volume_space_threshold" {
  description = "Threshold for triggering root volume space alerts, represented as a fraction of 1"
  type        = number
  default     = 0.2
}

variable "instance_memory_threshold" {
  description = "Threshold for triggering instance memory alerts, represented as a fraction of 1"
  type        = number
  default     = 0.2
}

variable "worker_volume_type" {
  type    = string
  default = "gp3"
}

variable "bastion_replication" {
  type    = number
  default = 1
}

variable "bastion_volume_type" {
  type    = string
  default = "gp3"
}

variable "enable_csi_vol_mod" {
  type    = bool
  default = true
}

variable "csi_tag_cluster_id" {
  description = "Tag each new EBS volume with KubernetesCluster=<cluster name> (EBS CSI driver extraVolumeTags)"
  type        = bool
  default     = true
}

variable "bastion_ssh_whitelist" {
  type    = list(string)
  default = ["0.0.0.0/0"]
}

variable "fabric_namespace_ro_service_accounts" {
  type        = list(string)
  description = "List of namespaces for read-only service accounts"
  default     = ["fabric-org1", "fabric-org2", "fabric-orderer"]
}

variable "fabric_namespace_snapshot_service_accounts" {
  type        = list(string)
  description = "List of namespaces for snapshot service accounts"
  default     = ["fabric-org1", "fabric-org2"]
}

variable "storage_s3_bucket_snapshot_prefix" {
  type    = string
  default = "fabric-snapshots"
}

variable "has_alt_admin_role" {
  type    = bool
  default = false
}

variable "k8s_alt_admin_role_arn" {
  type    = string
  default = ""
}

variable "custom_instance_userdata" {
  type    = string
  default = ""
}

variable "custom_instance_userdata_version" {
  type    = string
  default = ""
}

variable "remote_prom_query_role_arn" {
  description = "ARN of the remote account that will assume the Prometheus query role. If empty, no role is created."
  type        = string
  default     = ""
}

variable "eks_cluster_log_types" {
  description = "EKS control-plane log types to send to CloudWatch. Valid values: api, audit, authenticator, controllerManager, scheduler."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
}

variable "eks_cluster_log_group_class" {
  description = <<-EOT
    CloudWatch class of the EKS control-plane log group: STANDARD, or INFREQUENT_ACCESS (AWS now calls it Essentials), which costs half as much per GB ingested. INFREQUENT_ACCESS logs can be read only with Logs Insights: no live tail, metric filters or subscription filters.

    AWS cannot change the class of a log group, and Terraform cannot replace this one (see aws_cloudwatch_log_group.eks_cluster in eks-vpc). So on a running cluster, a new value fails the plan until the group is deleted by hand:
    1. Leave this variable at the class the group has now (put it back if you changed it), set eks_cluster_log_types = [] and apply. EKS creates a deleted group again, in the STANDARD class, while it still sends logs.
    2. A few minutes later, delete the log group /aws/eks/<cluster name>/cluster. This deletes its logs.
    3. Set this variable, restore eks_cluster_log_types and apply.

    Control-plane events between the two applies are never recorded, so check that the log types are back on.
  EOT
  type        = string
  default     = "STANDARD"

  validation {
    condition     = contains(["STANDARD", "INFREQUENT_ACCESS"], var.eks_cluster_log_group_class)
    error_message = "eks_cluster_log_group_class must be STANDARD or INFREQUENT_ACCESS. The AWS provider does not accept the new name, ESSENTIALS, yet."
  }
}

variable "prom_managed_scraper" {
  type        = bool
  default     = true
  description = <<-EOT
    Run AWS's managed collector, which scrapes the cluster and sends the
    samples to the AMP workspace. It costs $0.04 an hour (about $29 a month)
    before the first sample. A cluster with spare room can run its own
    collector instead: set false, and deploy one that writes to the workspace
    as the service account "prometheus" in the namespace "prometheus", whose
    IAM role this module makes either way. Deploy it first and check that its
    samples arrive, because the alert rules go silent without them. The other
    prom_* scrape inputs shape only the managed collector. On by default, so a
    new ref does not stop the metrics of an existing caller.
  EOT
}

variable "prom_scrape_interval" {
  type    = string
  default = "1m"
}

variable "prom_eval_interval" {
  type    = string
  default = "1m"
}

variable "coredns_rewrite_rules" {
  type = list(object({
    query  = string
    target = string
  }))
  default = []
}

# Envelope encryption of Kubernetes secrets (tf-modules#84). Off by default
# so a consumer that bumps the module ref sees no change to its cluster.
# A bool turns it on, not a non-empty key ARN, because the ARN is often a
# key made in the same apply: its value is unknown at plan time, and a
# count that depends on it fails the plan.
variable "eks_secrets_encryption" {
  type        = bool
  default     = false
  description = <<-EOT
    Envelope-encrypt Kubernetes secrets with eks_secrets_kms_key_arn.
    Turning it on for an existing cluster is an in-place update. It cannot
    be undone: turning it off again replaces the cluster, and EKS cannot
    change the key after, so pick a key that outlives the cluster. The
    module grants the cluster role use of the key; the key policy must allow
    that role too.
  EOT
}

variable "eks_secrets_kms_key_arn" {
  type        = string
  default     = ""
  description = "ARN of the KMS key for eks_secrets_encryption. Required when it is true."
}

# IMDSv2 on worker nodes (tf-modules#84). Off by default because a new
# launch template version rolls the managed node group, and a pod that
# still calls IMDSv1 breaks.
variable "worker_imdsv2_required" {
  type        = bool
  default     = false
  description = <<-EOT
    Require IMDSv2 session tokens on worker nodes, with a hop limit of 2 so
    pods (one hop past the node) still reach the metadata service. Turning
    it on makes a new launch template version: a managed node group rolls
    its nodes, and self-managed (ASG) nodes take it as they are replaced.
    Check first that no workload still uses IMDSv1.
  EOT
}

# Passed to aws-lambda-sns-slack-alerts and aws-cf-reverse-proxy; see lambda_runtime there for why it is an input.
variable "lambda_runtime" {
  type        = string
  default     = "nodejs26.x"
  description = "Node.js runtime of the monitoring Lambdas. The default needs AWS provider 6.58 or later; nodejs22.x works on 5.x."
}

variable "slack_alerts_chatbot_topic_arn" {
  type        = string
  default     = ""
  description = <<-EOT
    SNS topic that AWS Chatbot posts to Slack, in this or another account.
    Setting it turns the Slack alerts on with no webhook, so there is no URL to
    keep in Secrets Manager and in the Terraform state. Needs monitoring and
    alert_rules. The topic and its KMS key must admit the role of the alert
    Lambda (aws-lambda-sns-slack-alerts).

    Write the ARN out: it decides which resources exist, so an attribute of a
    topic that is not created yet fails the plan. A caller that moves here from
    a webhook loses the webhook secret, and AWS reserves its name for 30 days:
    to go back in that time, restore the secret and import it first.
  EOT
}

variable "prom_node_metrics" {
  type        = bool
  default     = false
  description = <<-EOT
    Also collect node memory and disk, running containers and persistent
    volume space. Without it the scraper stores none of them, so an alert on
    them can never fire. Off by default because AMP bills per ingested sample.
  EOT
}
