variable "region" {
  type    = string
  default = "us-east-1"
}

variable "assume_role_arn" {
  description = "Role in jake-ml-lab that Terraform assumes from the management account."
  type        = string
  default     = "arn:aws:iam::141353495183:role/OrganizationAccountAccessRole"
}

variable "bucket_name" {
  type    = string
  default = "jake-lora-lab"
}

variable "modal_workspace_id" {
  description = "Modal workspace ID pinned in the OIDC trust policy (sub claim)"
  type        = string
  default     = "ac-zu29n8qfeSPgHnBLD8NVYa"
}

variable "modal_environment" {
  description = "Modal environment name allowed to assume the role"
  type        = string
  default     = "main"
}

variable "alert_email" {
  description = "Email for budget alarms. No default: this repo is public. Set TF_VAR_alert_email or a gitignored *.auto.tfvars."
  type        = string
  sensitive   = true # keeps the address out of public CI plan output
}

variable "monthly_budget_usd" {
  type    = string
  default = "25"
}
