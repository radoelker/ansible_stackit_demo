output "servers" {
  value = {
    for name, s in stackit_server.server : name => {
      server_id = s.server_id
      public_ip = stackit_public_ip.pip[name].ip
    }
  }
}
