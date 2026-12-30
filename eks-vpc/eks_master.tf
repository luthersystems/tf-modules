module "luthername_eks_cluster" {
  source         = "../luthername"
  luther_project = var.luther_project
  aws_region     = var.aws_region
  luther_env     = var.luther_env
  org_name       = var.org_name
  component      = var.component
  resource       = "eks"
}

data "aws_eks_clusters" "existing" {}

data "aws_eks_cluster" "current" {
  count = contains(data.aws_eks_clusters.existing.names, module.luthername_eks_cluster.names[0]) ? 1 : 0
  name  = module.luthername_eks_cluster.names[0]
}

module "kubernetes_version_guard" {
  source  = "../k8s-version-compare"
  current = one(data.aws_eks_cluster.current[*].version) == null ? "" : one(data.aws_eks_cluster.current[*].version)
  desired = local.kubernetes_version
}

resource "aws_cloudwatch_log_group" "eks_cluster" {
  # Cannot depend on the aws_eks_cluster.app resource.
  name              = "/aws/eks/${module.luthername_eks_cluster.names[0]}/cluster"
  retention_in_days = 7
  log_group_class   = var.eks_cluster_log_group_class

  # AWS renamed INFREQUENT_ACCESS to ESSENTIALS and returns the new name since
  # December 2026, but the AWS provider (6.73) accepts only the old one. The
  # two never match, and a class change replaces the group, so without
  # ignore_changes every apply would delete the logs. The class still changes
  # when the variable does, through the trigger below.
  lifecycle {
    ignore_changes       = [log_group_class]
    replace_triggered_by = [terraform_data.eks_cluster_log_group_class]

    # ignore_changes also hides a group that really has the wrong class, which
    # would cost twice as much with no sign of it. So compare the live class,
    # and accept AWS's new name for INFREQUENT_ACCESS.
    postcondition {
      condition     = replace(coalesce(self.log_group_class, "STANDARD"), "ESSENTIALS", "INFREQUENT_ACCESS") == var.eks_cluster_log_group_class
      error_message = "The EKS log group's class is ${coalesce(self.log_group_class, "STANDARD")}, not ${var.eks_cluster_log_group_class}. Follow the steps in the description of eks_cluster_log_group_class. If EKS created the group, delete it and apply again; do not import it."
    }
  }
}

# Replaces the log group when the class variable changes, because the group
# itself ignores its class (see above). Terraform does not count the creation
# of this resource as a change, so upgrading the module and setting the class
# in one apply would keep the old class; the postcondition above fails that plan.
resource "terraform_data" "eks_cluster_log_group_class" {
  input = var.eks_cluster_log_group_class
}

resource "aws_eks_cluster" "app" {
  name                      = module.luthername_eks_cluster.names[0]
  role_arn                  = aws_iam_role.eks_master.arn
  enabled_cluster_log_types = var.eks_cluster_log_types
  version                   = local.kubernetes_version

  vpc_config {
    endpoint_private_access = true
    endpoint_public_access  = var.public_api
    public_access_cidrs     = var.public_access_cidrs
    security_group_ids      = [aws_security_group.eks_master.id]
    subnet_ids              = aws_subnet.net[*].id
  }

  access_config {
    authentication_mode                         = "API_AND_CONFIG_MAP"
    bootstrap_cluster_creator_admin_permissions = true
  }

  # Opt-in (var.eks_secrets_encryption), so the default plan has no block
  # and an existing cluster is unchanged. Adding the block later associates
  # the key in place; removing it replaces the cluster.
  dynamic "encryption_config" {
    for_each = var.eks_secrets_encryption ? [true] : []

    content {
      provider {
        key_arn = var.eks_secrets_kms_key_arn
      }
      resources = ["secrets"]
    }
  }

  tags = module.luthername_eks_cluster.tags

  depends_on = [
    aws_iam_role_policy_attachment.eks_master_AmazonEKSClusterPolicy,
    aws_iam_role_policy_attachment.eks_master_AmazonEKSServicePolicy,
    aws_iam_role_policy.eks_master_secrets_kms,
    aws_cloudwatch_log_group.eks_cluster,
  ]

  lifecycle {
    precondition {
      condition     = !var.eks_secrets_encryption || var.eks_secrets_kms_key_arn != ""
      error_message = "eks_secrets_encryption needs eks_secrets_kms_key_arn."
    }

    precondition {
      condition     = var.allow_kubernetes_version_rollback || !module.kubernetes_version_guard.is_downgrade
      error_message = "Refusing to roll back EKS Kubernetes version from ${join("", data.aws_eks_cluster.current[*].version)} to ${local.kubernetes_version}. Set allow_kubernetes_version_rollback = true only for an intentional rollback."
    }

    ignore_changes = [
      access_config[0].bootstrap_cluster_creator_admin_permissions
    ]
  }
}

output "aws_eks_cluster_version" {
  value = aws_eks_cluster.app.version
}

output "aws_eks_cluster_name" {
  value = aws_eks_cluster.app.name
}

output "aws_eks_cluster_arn" {
  value = aws_eks_cluster.app.arn
}

output "aws_eks_cluster_endpoint" {
  value = aws_eks_cluster.app.endpoint
}

data "tls_certificate" "eks" {
  url = aws_eks_cluster.app.identity[0].oidc[0].issuer
}

resource "aws_iam_openid_connect_provider" "app" {
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.eks.certificates[0].sha1_fingerprint]
  url             = aws_eks_cluster.app.identity[0].oidc[0].issuer
}

locals {
  oidc_provider_name = replace(
    aws_eks_cluster.app.identity[0].oidc[0].issuer,
    "/^https:[/][/]/",
    "",
  )
  oidc_provider_arn = aws_iam_openid_connect_provider.app.arn
}

output "oidc_provider_name" {
  value = local.oidc_provider_name
}

output "oidc_provider_arn" {
  value = local.oidc_provider_arn
}

output "oidc_provider_thumbprints" {
  value = aws_iam_openid_connect_provider.app.thumbprint_list
}

module "luthername_eks_master_role" {
  source         = "../luthername"
  luther_project = var.luther_project
  aws_region     = var.aws_region
  luther_env     = var.luther_env
  org_name       = var.org_name
  component      = var.component
  resource       = "role"
  subcomponent   = "eks"
}

resource "aws_iam_role" "eks_master" {
  name               = module.luthername_eks_master_role.names[0]
  assume_role_policy = data.aws_iam_policy_document.eks_assume_role.json
}

data "aws_iam_policy_document" "eks_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy_attachment" "eks_master_AmazonEKSClusterPolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.eks_master.name
}

resource "aws_iam_role_policy_attachment" "eks_master_AmazonEKSServicePolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSServicePolicy"
  role       = aws_iam_role.eks_master.name
}

# EKS encrypts and decrypts secrets with the cluster role, and neither
# managed policy above grants KMS, so the role needs these on the key
# (the actions the EKS secrets encryption guide lists). Only made when
# secrets encryption is on.
data "aws_iam_policy_document" "eks_master_secrets_kms" {
  count = var.eks_secrets_encryption ? 1 : 0

  statement {
    effect = "Allow"
    actions = [
      "kms:Encrypt",
      "kms:Decrypt",
      "kms:ListGrants",
      "kms:DescribeKey",
    ]
    resources = [var.eks_secrets_kms_key_arn]
  }
}

resource "aws_iam_role_policy" "eks_master_secrets_kms" {
  count  = var.eks_secrets_encryption ? 1 : 0
  name   = "eks-secrets-kms"
  role   = aws_iam_role.eks_master.id
  policy = data.aws_iam_policy_document.eks_master_secrets_kms[0].json
}

data "aws_kms_key" "volumes" {
  key_id = var.volumes_aws_kms_key_id
}

resource "aws_iam_role_policy" "eks_master_attach_volumes" {
  count = local.disable_csi_node_role ? 0 : 1

  role   = aws_iam_role.eks_master.name
  policy = data.aws_iam_policy_document.attach_volumes.json
}

data "aws_iam_policy_document" "attach_volumes" {

  statement {
    effect = "Allow"

    actions = [
      "ec2:AttachVolume",
      "ec2:DetachVolume",
    ]

    resources = ["*"]
  }

  statement {
    effect = "Allow"

    actions = [
      "kms:CreateGrant",
      "kms:Decrypt",
      "kms:Describe*",
      "kms:Encrypt",
      "kms:GenerateDataKey*",
      "kms:ReEncrypt*",
    ]

    resources = [data.aws_kms_key.volumes.arn]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ec2.${var.aws_region}.amazonaws.com"]
    }
  }
}

module "luthername_eks_master_nsg" {
  source         = "../luthername"
  luther_project = var.luther_project
  aws_region     = var.aws_region
  luther_env     = var.luther_env
  org_name       = var.org_name
  component      = var.component
  resource       = "nsg"
  subcomponent   = "eks"
}

resource "aws_security_group" "eks_master" {
  name        = module.luthername_eks_master_nsg.names[0]
  description = "Cluster communication with worker nodes"
  vpc_id      = aws_vpc.main.id

  egress {
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name         = module.luthername_eks_master_nsg.names[0]
    Project      = module.luthername_eks_master_nsg.luther_project
    Environment  = module.luthername_eks_master_nsg.luther_env
    Organization = module.luthername_eks_master_nsg.org_name
    Component    = module.luthername_eks_master_nsg.component
    Resource     = module.luthername_eks_master_nsg.resource
    ID           = module.luthername_eks_master_nsg.ids[0]
  }
}

resource "aws_security_group_rule" "eks_master_ingress_bastion" {
  count = var.use_bastion ? 1 : 0

  description              = "Allow bastion to communicate with the cluster API Server"
  security_group_id        = aws_security_group.eks_master.id
  type                     = "ingress"
  protocol                 = "tcp"
  from_port                = 443
  to_port                  = 443
  source_security_group_id = module.aws_bastion[0].aws_security_group_id
}

resource "aws_security_group_rule" "eks_master_ingress_worker_https" {
  description              = "Allow pods to communicate with the cluster API Server"
  security_group_id        = aws_security_group.eks_master.id
  type                     = "ingress"
  protocol                 = "tcp"
  from_port                = 443
  to_port                  = 443
  source_security_group_id = aws_security_group.eks_worker.id
}
