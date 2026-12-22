variable "aws_region" {
  type = string
}

variable "luther_project" {
  type = string
}

variable "luther_env" {
  type = string
}

variable "org_name" {
  type = string
}

variable "web_hook_url_secret_arn" {
  type = string
}

variable "web_hook_url_secret_region" {
  type    = string
  default = ""
}

variable "secret_kms_key_id" {
  type = string
}

variable "min_severity_level" {
  type    = string
  default = "MED"
}

variable "slack_channel" {
  type    = string
  default = "cloudwatch"
}

# An input, not a literal, because provider 5.x rejects nodejs26.x, and it
# checks a literal even where count is 0: a caller on provider 5.x could not
# take any newer release of these modules. Such a caller that creates this
# Lambda sets nodejs22.x until it moves to provider 6.58 or later. AWS
# supports Node.js 26 until April 2029, 22 until May 2027.
variable "lambda_runtime" {
  type        = string
  default     = "nodejs26.x"
  description = "Node.js runtime of the Lambda. The default needs AWS provider 6.58 or later; nodejs22.x works on 5.x."
}
