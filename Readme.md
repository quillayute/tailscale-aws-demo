Hi, I’m Todd.  Welcome to my take home assignment for the Tailscale Solutions Engineer.  Let me walk you through what we (me and Claude) built together: a private web service over Tailscale, using AWS and Terraform.

# **Overview**

I deployed a web server on AWS that has no public IP, and is reachable only over the Tailscale network. A subnet router makes the private subnet available to the tailnet, and a second server that isn't on the tailnet shows the route works. I used Terraform for deployment.

## **Why this use case?**

This seemed the most direct/simple way to demonstrate secure connectivity. Without Tailscale, reaching a private server means opening ports or running a VPN gateway or bastion host (yes, I had to look up and learn what a bastion host was\!).  Tailscale let me keep every inbound port closed and still reach the server by name, with access controlled by identity.

## **Architecture**

* A VPC with a private subnet for all servers.   
* A NAT gateway in a public subnet provides outbound-only internet access.  
* A web server joins the tailnet as `aws-web`, tagged `tag:webserver`.  
* A subnet router (`aws-subnet-router`) advertises only the private subnet (`10.0.1.0/24`) to the tailnet.  
* An internal app runs in the same subnet without Tailscale and accepts traffic only from the router.  
* Security groups have no internet-facing inbound rules.

## **Setup/Deployment**

1. Add `tag:webserver` and `tag:subnet-router` to the tailnet policy.  
2. Create two single-use auth keys, one per tag.  
3. Export them as `TF_VAR_ts_authkey_webserver` and `TF_VAR_ts_authkey_router`.  
4. Run `terraform init` and `terraform apply`.  
5. Approve the subnet route in the Tailscale admin console.

## **How to validate**

Screenshot of validations is at the end of this document.

From a device on the tailnet (unique ID: TmWadi7kzm11CNTRL)

* `curl http://aws-web` returns the web page.  
* `curl http://10.0.1.232 (the internal app’s private IP)` returns the internal app's page.  
* `ssh ec2-user@aws-web` opens a shell through Tailscale SSH, with no keys and no port 22\.

None of the servers has a public IP, so none can be reached from outside the tailnet.

## **Assumptions and prerequisites**

* This uses Terraform 1.5 or later, and AWS credentials (I used us-east-2).  
* A Tailscale account and a device on the tailnet to test from.  
* Tags defined in the tailnet policy before the auth keys are created.

  ## **What worked well**

* Terraform made the environment easy to destroy and rebuild, which I did more than once.  Several times, actually, as Terraform was relatively new to me.  
* Tags keep access rules about roles instead of IP addresses.  
* Advertising only the private subnet keeps exposure explicit.

  ## **What was difficult or surprising**

* In general, there was a misstep here or there, but nothing too major.  I’m not an expert with AWS/EC2, and I was surprised how clunky the interface is.  (Tailscale’s admin console is a pretty good UX IMO\!)  
* An AWS Organizations policy blocked EC2 actions in the first regions I tried, so I had to find the region the account allowed.  Again, more AWS clunkiness.  
* A failed boot script showed no visible error until I read the instance's cloud-init log.  
* Tags must exist in the policy before an auth key can use them.

  ## **What I would do differently**

* Honestly, this being my first time doing something like this \- I was just glad it worked.  Claude’s recommendations included:  
  * Use remote, encrypted Terraform state, since local state contains the auth keys (I would guess this just adds another layer of security)  
  * Avoid passing keys through Terraform, for example with an OAuth client or a secrets store (same as above)  
  * Add a second subnet router in another availability zone (just going a little deeper into the exercise)  
  * Manage the tailnet policy as code to get the benefit of GitOps  
    

**AI assistance**

* I tried as much as possible to be hands on, even if that meant things were a little more tedious.  It helped me get better acquainted with the Tailscale admin console itself; I typically even go so far as to physically type things in rather than copy/paste from docs or Claude because it gives it that ‘muscle memory’ touch.  
* I leveraged Claude to plan the architecture, draft the Terraform, and troubleshoot errors along the way.  
* I leveraged myself to run the deployment, make decisions on design (like advertising only the private subnet), and verify that everything worked.

