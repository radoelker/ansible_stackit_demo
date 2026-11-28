

# more detailed config with var.server_lst2 
locals {
  servers = {
    for name in var.server_list : name => {
      machine_type = null # coalesce() falls back to var.machine_type
      disk_size    = 64
    }
  }
}

resource "stackit_key_pair" "rdo_key" {
  name       = "rdo-ssh-key"
  public_key = file("~/.ssh/id_ed25519.pub")
}

resource "stackit_network" "rdo_network" {
  project_id         = var.project_id
  name               = "ansible-demo-network"
  ipv4_prefix_length = 24
}

resource "stackit_security_group" "web_sg" {
  project_id  = var.project_id
  name        = "web-server-sg"
  description = "Security group for web servers allowing HTTP, HTTPS, ssh"
}

# Allow inbound HTTP (port 80) from anywhere
resource "stackit_security_group_rule" "allow_http" {
  project_id        = var.project_id
  security_group_id = stackit_security_group.web_sg.security_group_id
  direction         = "ingress"
  description       = "Allow http from anywhere"
  ether_type        = "IPv4"
  ip_range          = "0.0.0.0/0" # anythere
  protocol = {
    name = "tcp"
  }
  port_range = {
    min = 80
    max = 80
  }
}

# Allow inbound HTTPS (port 443) from anywhere
resource "stackit_security_group_rule" "allow_https" {
  project_id        = var.project_id
  security_group_id = stackit_security_group.web_sg.security_group_id
  direction         = "ingress"
  description       = "Allow https from anywhere"
  ether_type        = "IPv4"
  ip_range          = "0.0.0.0/0" # anythere
  protocol = {
    name = "tcp"
  }
  port_range = {
    min = 443
    max = 443
  }
}

# Allow inbound SSH from your IP address only
resource "stackit_security_group_rule" "allow_ssh" {
  project_id        = var.project_id
  security_group_id = stackit_security_group.web_sg.security_group_id
  direction         = "ingress"
  description       = "Allow SSH from my IP"
  ether_type        = "IPv4"
  ip_range          = var.ip_address_ssh_home # your public ssh address
  protocol = {
    name = "tcp"
  }
  port_range = {
    min = 22
    max = 22
  }
}


resource "stackit_network_interface" "nic" {
  for_each           = local.servers
  project_id         = var.project_id
  network_id         = stackit_network.rdo_network.network_id
  name               = "${each.key}-nic"
  security_group_ids = [stackit_security_group.web_sg.security_group_id]
}

resource "stackit_public_ip" "pip" {
  for_each             = local.servers
  project_id           = var.project_id
  network_interface_id = stackit_network_interface.nic[each.key].network_interface_id
}

resource "stackit_server" "server" {
  for_each           = local.servers
  project_id         = var.project_id
  name               = each.key
  machine_type       = coalesce(each.value.machine_type, var.machine_type)
  network_interfaces = [stackit_network_interface.nic[each.key].network_interface_id]
  keypair_name       = stackit_key_pair.rdo_key.name

  boot_volume = {
    size        = each.value.disk_size
    source_type = "image"
    source_id   = var.image_id
  }
}


