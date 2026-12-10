variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "us-west-2"
}

variable "project_name" {
  description = "Prefix used for resource names and tags."
  type        = string
  default     = "tailscale-demo"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Holds only the NAT gateway. No instances live here."
  type        = string
  default     = "10.0.0.0/24"
}

variable "private_subnet_cidr" {
  description = "Where the webserver and subnet router live. This is also the CIDR advertised to the tailnet."
  type        = string
  default     = "10.0.1.0/24"
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "webserver_hostname" {
  description = "Tailscale machine name for the webserver (becomes its MagicDNS name)."
  type        = string
  default     = "aws-web"
}

variable "router_hostname" {
  description = "Tailscale machine name for the subnet router."
  type        = string
  default     = "aws-subnet-router"
}

# Create these by hand in the Tailscale admin console (Settings > Keys).
# Each key should be tagged (tag:webserver / tag:subnet-router), single-use, short expiry.
variable "ts_authkey_webserver" {
  description = "Tailscale auth key for the webserver node (tagged tag:webserver)."
  type        = string
  sensitive   = true
}

variable "ts_authkey_router" {
  description = "Tailscale auth key for the subnet router node (tagged tag:subnet-router)."
  type        = string
  sensitive   = true
}

variable "advertise_routes" {
  description = "CIDRs the subnet router advertises to the tailnet. An empty list advertises only the private subnet. Keep this narrow: a route defines what the tailnet can even attempt to reach."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.advertise_routes : can(cidrhost(c, 0))])
    error_message = "Every entry in advertise_routes must be a valid CIDR block, such as 10.0.1.0/24."
  }
}

variable "enable_tailscale_ssh" {
  description = "Enable Tailscale SSH on the tailnet nodes so you can ssh to them over the tailnet with no keys and no port 22."
  type        = bool
  default     = true
}
