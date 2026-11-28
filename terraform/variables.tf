variable "service_account_key_path" {
  description = "Path to the Service Account Key (JSON) for the STACKIT Terraform Provider"
  type        = string
}

variable "region" {
  description = "Region in the STACKIT Cloud"
  type        = string
  default     = "eu01"
}

variable "project_id" {
  description = "STACKIT project ID in which the resources are created"
  type        = string
}

variable "ip_address_ssh_home" {
  description = "The IP address you specify for SSH access; format: 16.148.155.2/32"
  type        = string
}

variable "image_id" {
  description = "ID of the OS image used for the server's boot volume"
  type        = string
}

variable "machine_type" {
  description = "Machine type (flavor) of the server, e.g. g2i.1"
  type        = string
}

variable "server_list" {
  description = "List of servers to build"
  type        = list(string)
  default     = ["tick", "trick", "track"]
}

variable "server_lst2" {
  type = list(object({
    name         = string
    machine_type = optional(string) # falls back to var.machine_type
    disk_size    = optional(number, 64)
  }))
  default = [
    { name = "web-01" },
    { name = "web-02" },
    { name = "db-01", machine_type = "g2i.2", disk_size = 128 },
  ]
}

