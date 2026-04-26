variable "bigip_address" {
  description = "BIG-IP management IP or hostname."
  type        = string
}

variable "bigip_username" {
  description = "BIG-IP username."
  type        = string
}

variable "bigip_password" {
  description = "BIG-IP password."
  type        = string
  sensitive   = true
}

variable "partition" {
  description = "BIG-IP partition for LTM objects."
  type        = string
  default     = "Common"
}

variable "environment" {
  description = "Environment name used in object naming."
  type        = string
}

variable "pool_monitor" {
  description = "Default monitor(s) attached to pools unless overridden per VIP."
  type        = list(string)
  default     = ["/Common/tcp"]
}

variable "virtual_server_profiles" {
  description = "Default profiles attached to virtual servers unless overridden per VIP."
  type        = list(string)
  default     = ["/Common/tcp"]
}

variable "source_address_translation" {
  description = "Source address translation mode for the virtual servers."
  type        = string
  default     = "automap"
}

variable "load_balancing_mode" {
  description = "Default LTM pool load-balancing mode unless overridden per VIP."
  type        = string
  default     = "round-robin"
}

variable "cluster_config_path" {
  description = "Directory containing one YAML file per cluster."
  type        = string
  default     = "config/clusters"
}

variable "gtm_applications_file" {
  description = "YAML file containing GTM application definitions."
  type        = string
  default     = "config/gtm-applications.yaml"
}
