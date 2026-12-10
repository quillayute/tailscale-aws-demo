locals {
  # Routes advertised to the tailnet. Defaults to the private subnet only.
  advertise_routes = length(var.advertise_routes) > 0 ? var.advertise_routes : [var.private_subnet_cidr]
}

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

# ---------------------------------------------------------------------------
# Break-glass access via SSM Session Manager (outbound-only, no inbound ports).
# Handy if a Tailscale install fails at boot. Remove if you don't want it.
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ssm" {
  name               = "${var.project_name}-ssm"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ssm" {
  name = "${var.project_name}-ssm"
  role = aws_iam_role.ssm.name
}

# ---------------------------------------------------------------------------
# Security groups: zero internet-facing inbound rules.
# ---------------------------------------------------------------------------
resource "aws_security_group" "router" {
  name_prefix = "${var.project_name}-router-"
  description = "Tailscale subnet router - no inbound"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.project_name}-router-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_egress_rule" "router_all" {
  security_group_id = aws_security_group.router.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  description       = "Outbound for Tailscale control plane, DERP relays and package installs"
}

resource "aws_security_group" "webserver" {
  name_prefix = "${var.project_name}-web-"
  description = "Private webserver - HTTP only from the subnet router"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.project_name}-web-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_egress_rule" "web_all" {
  security_group_id = aws_security_group.webserver.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  description       = "Outbound for Tailscale control plane, DERP relays and package installs"
}

# Needed only for the subnet-route path (router forwards tailnet traffic to the web server's VPC IP).
# Reaching the web server by its own Tailscale identity needs no inbound rule at all.
resource "aws_vpc_security_group_ingress_rule" "web_http_from_router" {
  security_group_id            = aws_security_group.webserver.id
  referenced_security_group_id = aws_security_group.router.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  description                  = "HTTP from the Tailscale subnet router only"
}

# ---------------------------------------------------------------------------
# Instances
# ---------------------------------------------------------------------------
resource "aws_instance" "webserver" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.private.id
  vpc_security_group_ids      = [aws_security_group.webserver.id]
  iam_instance_profile        = aws_iam_instance_profile.ssm.name
  associate_public_ip_address = false

  user_data = templatefile("${path.module}/templates/webserver.sh.tftpl", {
    ts_authkey  = var.ts_authkey_webserver
    ts_hostname = var.webserver_hostname
    enable_ssh  = var.enable_tailscale_ssh
  })
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "${var.project_name}-webserver" }

  # Instance needs working egress at first boot to install packages and reach Tailscale.
  depends_on = [aws_route.private_nat]
}

resource "aws_instance" "subnet_router" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.private.id
  vpc_security_group_ids      = [aws_security_group.router.id]
  iam_instance_profile        = aws_iam_instance_profile.ssm.name
  associate_public_ip_address = false

  user_data = templatefile("${path.module}/templates/subnet-router.sh.tftpl", {
    ts_authkey       = var.ts_authkey_router
    ts_hostname      = var.router_hostname
    advertise_routes = join(",", local.advertise_routes)
    enable_ssh       = var.enable_tailscale_ssh
  })
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "${var.project_name}-subnet-router" }

  depends_on = [aws_route.private_nat]
}

# ---------------------------------------------------------------------------
# Internal app: deliberately NOT on the tailnet. No Tailscale, no public IP.
# The only way to reach it from a laptop is through the subnet router's route.
# ---------------------------------------------------------------------------
resource "aws_security_group" "internal_app" {
  name_prefix = "${var.project_name}-internal-app-"
  description = "Internal app - HTTP only from the subnet router"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.project_name}-internal-app-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_egress_rule" "internal_app_all" {
  security_group_id = aws_security_group.internal_app.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  description       = "Outbound for package installs via the NAT gateway"
}

resource "aws_vpc_security_group_ingress_rule" "internal_app_http_from_router" {
  security_group_id            = aws_security_group.internal_app.id
  referenced_security_group_id = aws_security_group.router.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  description                  = "HTTP from the Tailscale subnet router only"
}

resource "aws_instance" "internal_app" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.private.id
  vpc_security_group_ids      = [aws_security_group.internal_app.id]
  iam_instance_profile        = aws_iam_instance_profile.ssm.name
  associate_public_ip_address = false

  user_data                   = file("${path.module}/templates/internal-app.sh")
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = { Name = "${var.project_name}-internal-app" }

  depends_on = [aws_route.private_nat]
}
