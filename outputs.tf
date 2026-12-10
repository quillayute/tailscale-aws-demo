output "webserver_private_ip" {
  value = aws_instance.webserver.private_ip
}

output "subnet_router_private_ip" {
  value = aws_instance.subnet_router.private_ip
}

output "internal_app_private_ip" {
  description = "Private IP of the app that is NOT on the tailnet. Reach it only through the subnet router."
  value       = aws_instance.internal_app.private_ip
}

output "advertised_routes" {
  description = "Approve these routes for the subnet router in the Tailscale admin console."
  value       = local.advertise_routes
}

output "test_urls" {
  description = "Run these from a device on your tailnet."
  value = {
    webserver_via_tailscale_name  = "http://${var.webserver_hostname}"
    webserver_via_subnet_route    = "http://${aws_instance.webserver.private_ip}"
    internal_app_via_subnet_route = "http://${aws_instance.internal_app.private_ip}"
  }
}
