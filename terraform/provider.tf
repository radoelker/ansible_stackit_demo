terraform {
  required_providers {
    stackit = {
      source  = "stackitcloud/stackit"
      version = "0.123.0"
    }
  }
}

provider "stackit" {
  service_account_key_path = var.service_account_key_path
  default_region           = var.region
  # Authentication uses the recommended Key-Flow (see Module 2).
  # The deprecated Token-Flow (service_account_token) should only be used for legacy setups.
}


