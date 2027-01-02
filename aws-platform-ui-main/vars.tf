variable "luther_env" {
  type = string
}

variable "domain" {
  type    = string
  default = ""
}

variable "kubernetes_version" {
  type = string
}

variable "allow_kubernetes_version_rollback" {
  description = "Explicit override to allow an intentional rollback to a lower Kubernetes version."
  type        = bool
  default     = false
}

variable "env_static_s3_bucket_arn" {
  type    = string
  default = ""
}

variable "storage_kms_key_arn" {
  type = string
}

variable "eks_worker_count" {
  type    = number
  default = 1
}

variable "eks_worker_spot_price" {
  type    = string
  default = ""
}

variable "eks_worker_instance_type" {
  type    = string
  default = "t3a.large"
}

# Extra instance types the spot worker node group may use (see
# eks-vpc's worker_spot_instance_types). Needs eks_worker_spot_price.
variable "eks_worker_spot_instance_types" {
  type    = list(string)
  default = []
}

variable "luther_project" {
  type    = string
  default = "plt"
}

variable "shared_asset_kms_key_arns" {
  type    = list(string)
  default = []
}

variable "additional_ansible_facts" {
  type    = map(string)
  default = {}
}

variable "ansible_relative_path" {
  type    = string
  default = "../ansible"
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

variable "monitoring" {
  type    = bool
  default = false
}

variable "preserve_coredns" {
  type    = bool
  default = true
}

# Enforce Kubernetes NetworkPolicy objects (eks-vpc's
# cni_enable_network_policy). null (the default) leaves the addon's
# configuration unchanged; use false to turn enforcement off after it was on.
variable "cni_enable_network_policy" {
  type    = bool
  default = null
}

variable "slack_alerts_web_hook_url_secret" {
  type    = string
  default = ""
}

variable "worker_volume_type" {
  type    = string
  default = "gp3"
}

variable "enable_csi_vol_mod" {
  type    = bool
  default = true
}

variable "csi_tag_cluster_id" {
  description = "Tag each new EBS volume with KubernetesCluster=<cluster name>, which the DLM snapshot policy selects"
  type        = bool
  default     = true
}

variable "common_static_s3_bucket_arn" {
  type    = string
  default = ""
}

variable "common_external_s3_bucket_arn" {
  type    = string
  default = ""
}

variable "k8s_alt_admin_role_arn" {
  type    = string
  default = ""
}

variable "has_alt_admin_role" {
  type    = bool
  default = false
}

variable "logs" {
  type    = bool
  default = false
}

variable "aws_cloudwatch_retention_days" {
  type    = number
  default = 90
}

variable "custom_instance_userdata" {
  type    = string
  default = ""
}

variable "custom_instance_userdata_version" {
  type    = string
  default = ""
}

variable "eks_root_volume_size_gb" {
  type    = number
  default = 30
}


variable "enable_dlm_snapshots" {
  description = "Enable EBS volume snapshots"
  type        = bool
  default     = false
}

variable "ebs_cross_region_settings" {
  type = list(object({
    region        = string
    cmk_arn       = string
    interval      = number
    interval_unit = string
  }))
  default = []
}

variable "snapshot_retention_days" {
  description = "Number of days to retain snapshots"
  type        = number
  default     = 7
}

variable "snapshot_frequency_hours" {
  description = "Frequency of snapshots in hours"
  type        = number
  default     = 2
}

variable "coredns_rewrite_rules" {
  type = list(object({
    query  = string
    target = string
  }))
  default = [
    { query = "orderer0.luther.systems", target = "fabric-orderer0.fabric-orderer.svc.cluster.local" },
    { query = "orderer1.luther.systems", target = "fabric-orderer1.fabric-orderer.svc.cluster.local" },
    { query = "orderer2.luther.systems", target = "fabric-orderer2.fabric-orderer.svc.cluster.local" },
    { query = "peer0.org1.luther.systems", target = "fabric-peer0-org1.fabric-org1.svc.cluster.local" },
    { query = "peer1.org1.luther.systems", target = "fabric-peer1-org1.fabric-org1.svc.cluster.local" },
    { query = "peer2.org1.luther.systems", target = "fabric-peer2-org1.fabric-org1.svc.cluster.local" },
    { query = "peer0.org2.luther.systems", target = "fabric-peer0-org2.fabric-org2.svc.cluster.local" },
    { query = "peer1.org2.luther.systems", target = "fabric-peer1-org2.fabric-org2.svc.cluster.local" },
    { query = "peer2.org2.luther.systems", target = "fabric-peer2-org2.fabric-org2.svc.cluster.local" },
    { query = "ca.org1.luther.systems", target = "fabric-ca.fabric-org1.svc.cluster.local" },
    { query = "ca.org2.luther.systems", target = "fabric-ca.fabric-org2.svc.cluster.local" }
  ]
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
  description = "Prometheus scrape interval for the in-cluster scraper."
  type        = string
  default     = "1m"
}

variable "eks_public_access_cidrs" {
  description = "CIDR blocks allowed to reach the EKS public API endpoint (passed to eks-vpc's public_access_cidrs). The default allows any address, the same as before this variable existed."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

# EKS secrets encryption and IMDSv2 on nodes (tf-modules#84). Both are off
# by default so that a ref bump changes no cluster: each needs a planned
# turn-on per cluster. See the eks-vpc variables of the same names.
variable "eks_secrets_encryption" {
  type        = bool
  default     = false
  description = "Envelope-encrypt Kubernetes secrets with eks_secrets_kms_key_arn (eks-vpc eks_secrets_encryption). An in-place update; it cannot be undone, since turning it off replaces the cluster."
}

variable "eks_secrets_kms_key_arn" {
  type        = string
  default     = ""
  description = "KMS key ARN for eks_secrets_encryption, for example aws-platform-ui-storage's kms_key_eks_secrets_arn. Use a key that outlives the cluster. Required when eks_secrets_encryption is true."

  # A key ARN, not an alias or key ID: eks-vpc grants the cluster role KMS
  # use on exactly this ARN, and a grant on an alias ARN does not cover the
  # key, so EKS would fail at apply time instead of here.
  validation {
    condition     = var.eks_secrets_kms_key_arn == "" ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[a-zA-Z0-9-]+$", var.eks_secrets_kms_key_arn))
    error_message = "eks_secrets_kms_key_arn must be a KMS key ARN (arn:aws:kms:<region>:<account>:key/<id>), not an alias or key ID."
  }
}

variable "eks_worker_imdsv2_required" {
  type        = bool
  default     = false
  description = "Require IMDSv2 on worker nodes, hop limit 2 (eks-vpc worker_imdsv2_required). Rolls every node; check first that no pod calls IMDSv1."
}

# Passed to eks-vpc; see lambda_runtime there for why it is an input.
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

variable "alert_rules" {
  type        = string
  default     = ""
  description = "Prometheus rules file (YAML) for the alerts. Empty uses the eks-vpc default rules, which need a node exporter and a metrics page on every pod. Required with slack_alerts_chatbot_topic_arn."
}
