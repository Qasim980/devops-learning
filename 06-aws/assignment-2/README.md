# AWS Assignment 2 – Application Load Balancer with Auto Scaling

For this assignment I put two web servers behind an Application Load Balancer (ALB), with the servers in private subnets so the ALB is the only way in from the internet. I reused the VPC from Assignment 1 and extended it across a second Availability Zone. For the bonus I added a custom domain with Route 53, HTTPS with a free ACM certificate, and an Auto Scaling Group that replaces failed servers by itself.

**Region:** eu-west-2 (London)
**OS:** Amazon Linux 2023
**Instance type:** t3.micro
**Live URL (while running):** `https://aws.qasimsabir.co.uk`

---

## Architecture

![Architecture diagram](screenshots/aws-assignment-2-architecture.png)

| Resource | CIDR / value | AZ |
|---|---|---|
| VPC (`assignment1-vpc`) | `10.0.0.0/16` | – |
| Public subnet (from Assignment 1) | `10.0.1.0/24` | eu-west-2a |
| Public subnet (new) | `10.0.3.0/24` | eu-west-2b |
| Private subnet (from Assignment 1) | `10.0.2.0/24` | eu-west-2a |
| Private subnet 2 (new) | `10.0.4.0/24` | eu-west-2b |
| NAT Gateway | Elastic IP `13.43.66.18` | eu-west-2a |
| ALB | `assignment2-alb`, internet-facing | 2a + 2b |
| Domain | `aws.qasimsabir.co.uk` (Route 53, delegated from Cloudflare) | – |

How a request flows:

```
User → aws.qasimsabir.co.uk (Route 53 Alias)
     → ALB in the public subnets (HTTP:80 redirects to HTTPS:443)
     → Target group (health check on /)
     → EC2 in a private subnet (nginx on port 80)
```

---

## Step 1 – Extending the Assignment 1 VPC

Assignment 1 only used one AZ (`eu-west-2a`). An ALB has to sit in **at least two AZs**, so I added a second public subnet and a second private subnet in `eu-west-2b`, and associated them with the existing `public-rt` and `private-rt` route tables.

I had deleted the NAT Gateway after Assignment 1 to save money, so I created a new one in the public subnet. The private servers need it to download nginx when they first boot. I reused the leftover Elastic IP from Assignment 1 instead of allocating a new one, then pointed the private route table's `0.0.0.0/0` route at the new NAT (it had been showing as a **blackhole** because the old NAT no longer existed).

![NAT Gateway](screenshots/ss-natgateway.png)
![Elastic IP attached to the NAT Gateway](screenshots/ss-elasticip.png)

## Step 2 – Security groups

The key part of this assignment is that the web servers only accept traffic from the load balancer, not from the internet.

**assignment2-alb-sg** (on the ALB)
- HTTP (80) from `0.0.0.0/0`
- HTTPS (443) from `0.0.0.0/0` (added for the bonus)

![ALB security group](screenshots/ss-alb-sg.png)

**assignment2-web-sg** (on the EC2 instances)
- HTTP (80) from `assignment2-alb-sg` only
- SSH (22) from `bastion-sg` (left in from Assignment 1 as a fallback. I ended up using Session Manager instead, so this could be removed)

![Web security group](screenshots/ss-web-sg.png)

The HTTP rule uses the ALB's security group as the source instead of an IP range. The ALB's IP addresses change as AWS scales it, but the security group reference always matches. It's also tighter than allowing the whole VPC CIDR, because anything else in the VPC (a bastion, a test server, a compromised instance) still can't reach the web servers.

## Step 3 – EC2 instances with user data

I launched one instance in each private subnet with **no public IP**. Each server installs and configures nginx by itself on first boot using a user data script. The same script runs on both servers. It asks the instance metadata service (IMDSv2) which AZ and private IP it has, so each one returns different content without me hard-coding anything.

```bash
#!/bin/bash
dnf install -y nginx

TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
AZ=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/placement/availability-zone)
IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/local-ipv4)

echo "<h1>Hello from $(hostname)</h1><p>AZ: $AZ | Private IP: $IP</p>" \
  > /usr/share/nginx/html/index.html

systemctl enable --now nginx
```

Both instances have a private IP only, and no public IPv4 address, so there's nothing on the internet to connect to directly:

![Instance in eu-west-2a](screenshots/ss-instance-2a.png)
![Instance in eu-west-2b](screenshots/ss-instance-2b.png)

The system log shows cloud-init installing nginx from the user data script on first boot:

![System log showing nginx install](screenshots/ss-systemlog-nginx.png)

### Access without SSH – Session Manager

I didn't keep the bastion from Assignment 1, so to get a shell on the private instances I used **AWS Systems Manager Session Manager**. I created an IAM role (`assignment2-ec2-ssm-role`) with the `AmazonSSMManagedInstanceCore` policy and attached it to the instances. The SSM agent is preinstalled on Amazon Linux 2023 and reaches AWS through the NAT Gateway. That gives a browser terminal with no SSH port, no keys and no public IP.

![Session Manager showing nginx running](screenshots/ss-sessiomanager.png)

## Step 4 – Target group and health checks

I created `assignment2-tg` (instances, HTTP:80) with a health check on `/`. I lowered the healthy threshold to 2 and the interval to 10 seconds so a server is marked healthy, or pulled out of rotation, in about 20 seconds instead of a couple of minutes.

![Health check settings](screenshots/ss-targetgroups-healthcheck.png)

Both targets healthy, one in each AZ:

![Target group with two healthy targets](screenshots/ss-targetgroups.png)

## Step 5 – Application Load Balancer

`assignment2-alb` is internet-facing, placed in the two **public** subnets (`10.0.1.0/24` in 2a and `10.0.3.0/24` in 2b), uses `assignment2-alb-sg`, and forwards to `assignment2-tg`.

![ALB details and subnets](screenshots/ss-alb-details-subnets.png)
![ALB security group attached](screenshots/ss-alb-securitygroups.png)

## Step 6 – Testing

Visiting the ALB DNS name and refreshing alternates between the two servers in different AZs:

![First version of the page from eu-west-2a](screenshots/ss-webpage-2a.png)
![First version of the page from eu-west-2b](screenshots/ss-webpage-2b.png)

---

## Bonus – Route 53 domain with an Alias record

My domain `qasimsabir.co.uk` is managed in Cloudflare from the networking module, and I didn't want to move it. Instead I **delegated a subdomain**: I created a public hosted zone in Route 53 for `aws.qasimsabir.co.uk`, then added Route 53's four name servers as `NS` records for `aws` in Cloudflare. Cloudflare still runs the main domain, and Route 53 is in charge of everything under `aws.`.

![Cloudflare NS records](screenshots/ss-cloudflare-records.png)

`dig` confirms the delegation is working:

![dig NS output](screenshots/ss-dig%20NS.png)

Then I created an **A record with Alias** at the top of the zone pointing to the ALB. A normal CNAME isn't allowed at the top (apex) of a zone, but an Alias is, and Route 53 resolves the ALB's current IPs itself.

![Route 53 records](screenshots/ss-route53-records.png)

## Bonus – HTTPS with ACM

I requested a free public certificate for `aws.qasimsabir.co.uk` in **ACM in eu-west-2** (it has to be in the same region as the ALB). I used DNS validation, and because the zone is in Route 53, the "Create records in Route 53" button added the validation CNAME for me.

![ACM certificate issued](screenshots/ss-acm-certificate.png)

On the ALB I:
- opened **443** on `assignment2-alb-sg`
- added an **HTTPS:443** listener that forwards to `assignment2-tg` using the ACM certificate
- changed the **HTTP:80** listener to **redirect to HTTPS** with a 301

![ALB listeners](screenshots/ss-alb-listeners.png)

`curl -I` shows HTTP being redirected to HTTPS:

![curl -I showing the 301 redirect](screenshots/ss-curl%20-I.png)

And the browser shows a valid certificate:

![Certificate details in the browser](screenshots/ss-certificatedetails.png)

TLS is terminated at the ALB, and traffic from the ALB to the instances is plain HTTP inside the VPC. That's a common setup. Some industries require re-encrypting it all the way to the server too.

## Bonus – Auto Scaling Group

### Launch template

I created a launch template (`assignment2-web-lt`) with the Amazon Linux 2023 AMI, `assignment2-web-sg`, the SSM IAM role and the user data script. It ended up with three versions: the original, then two changes to the web page.

![Launch template versions](screenshots/ss-launchtemplate-versions.png)

### Auto Scaling Group

`assignment2-asg` settings:
- Desired 2, min 2, max 4
- Both **private** subnets (2a and 2b)
- Attached to `assignment2-tg`
- Target tracking scaling policy on average CPU at 50%

![ASG details](screenshots/ss-asg-details.png)

I turned on **ELB health checks** as well as the default EC2 checks, with a 120-second grace period. With only EC2 checks, the ASG would only replace an instance if the VM itself failed. With ELB checks, it also replaces instances where nginx has stopped responding. The grace period gives a new instance time to finish its user data before it's judged.

![ASG health checks](screenshots/ss-healthchecks.png)

### Rolling update with Instance Refresh

To change the web page, I edited the launch template's user data instead of logging into the servers. Saving a new template version doesn't change running instances, so I ran an **Instance Refresh** with 50% minimum healthy. It replaced one instance at a time, so one server was always serving and there was no downtime.

![Instance refresh successful](screenshots/ss-instance-refresh.png)
![Activity history showing the rolling replacement](screenshots/ss-activity-history.png)

The final page, styled to match my [Turnstile](https://github.com/Qasim980/Turnstile) project, shows which AZ served each request, with a different colour for each AZ:

![Final page from eu-west-2a](screenshots/ss-webpage-2a-final.png)
![Final page from eu-west-2b](screenshots/ss-webpage-2b-final.png)

### Self-healing test

I terminated one of the ASG's instances by hand. The ASG noticed it was below its desired capacity and launched a replacement automatically within seconds:

![Automatic instance replacement](screenshots/ss-automatic-instance-replacement.png)

---

## Issues I ran into

- **The ALB DNS name timed out.** DNS resolved to two public IPs, but `curl -v` timed out on both, which meant packets were being dropped rather than reaching an app. The ALB still had the `default` security group attached instead of `assignment2-alb-sg`, so nothing allowed port 80 in. Attaching the right SG fixed it.

  ![curl -v timeout](screenshots/ss-curl%20-v%20timeout.png)

- **I launched the instances before adding user data.** User data only runs on the first boot, so adding it afterwards wouldn't do anything. I used "Launch more like this" to create new instances with the script, then terminated the old ones.
- **The target group showed 0 registered targets.** I had ticked the instances but not clicked "Include as pending below", so they were never actually registered.
- **The ASG asked for vCPUs and memory.** The wizard had switched to "override launch template" mode. I set the instance type manually instead.
- **Instance Refresh finished in one second and changed nothing.** The ASG was using the launch template's *Default* version (still version 1), so the instances already "matched". Switching the ASG to the new version and running the refresh again fixed it. *Latest* always follows the newest version, while *Default* only changes when you set it.
- **eu-west-2b kept showing the old page after the refresh.** My two hand-built instances were still registered in the target group. The refresh only replaces instances the ASG launched, and attaching an ASG to a target group doesn't remove anything that's already registered. Deregistering and terminating them fixed it.
- **Six instances in the console.** Terminated instances stay visible for up to about an hour, so only the "Running" ones mattered.
- **Chrome refreshes sometimes looked "stuck" on one server.** The ALB balances every request, not every page view. Chrome also requests `/favicon.ico` on each load, and can serve cached copies of the page without sending a request at all. A `curl` loop showed the alternation properly.

---

## What I'd improve

- Run a NAT Gateway in each AZ. Right now there's one NAT in 2a, so if that AZ failed, the instances in 2b would lose outbound internet
- Remove the leftover SSH rule from `assignment2-web-sg`, since Session Manager means port 22 isn't needed at all
- Pin the ASG to a specific launch template version and promote releases by changing the default version, so a template edit can't go live by accident
- Lower the target group's deregistration delay from the default 300 seconds, because this static page doesn't need five minutes to drain, and it would make refreshes much quicker
- Add CloudWatch alarms on `UnHealthyHostCount` and ALB 5xx errors
- Rebuild the whole thing in Terraform so it's repeatable

---

## Cleanup

To avoid charges I deleted resources in this order: Auto Scaling Group (deleting it first, otherwise it relaunches anything I terminate) → ALB → target group → launch template → NAT Gateway → released the Elastic IP → ACM certificate → Route 53 records and hosted zone → the `aws` NS records in Cloudflare.
