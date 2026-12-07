# ☁️ AWS Module

This module covers the core AWS building blocks for running an app in the cloud: networking (VPC), servers (EC2), load balancing, auto scaling, DNS, certificates and monitoring. Everything here was built by hand in the console first, so I understand how the pieces connect before automating them with Terraform.

---

## 📁 What's in this folder

```
06-aws/
├── README.md        ← you are here
├── assignment-1/    ← Custom VPC, bastion host, CloudWatch alarm
└── assignment-2/    ← ALB + Auto Scaling Group, Route 53, HTTPS
```

---

## 📝 Key notes

**Networking**
- A **VPC** is your own private network in AWS. **Subnets** split it into smaller ranges, each in one Availability Zone (AZ).
- A subnet is only "public" because its **route table** sends `0.0.0.0/0` to an **Internet Gateway**. Private subnets send it to a **NAT Gateway** instead, which allows outbound traffic only.
- The NAT Gateway lives in a *public* subnet, because it needs internet access itself.

**Security**
- **Security groups** are stateful: allow traffic in, and the reply is allowed out automatically.
- Use another security group as the source (e.g. "only from the ALB") instead of IP ranges. It keeps working when IPs change and is tighter than allowing the whole VPC.
- **Session Manager** (SSM) gives shell access with no SSH port, keys or public IP. It replaces a bastion host.

**High availability**
- An **ALB** spreads requests across servers and must sit in at least two AZs. **Target groups** plus **health checks** decide which servers get traffic.
- A **launch template** is the recipe for a server; an **Auto Scaling Group** keeps the right number running and replaces unhealthy ones. Turn on ELB health checks so it also catches a dead app, not just a dead VM.
- Editing a launch template doesn't touch running servers. **Instance Refresh** rolls the change out one server at a time.

**DNS and HTTPS**
- Route 53 **Alias** records can point the top of a domain at an ALB, which a CNAME can't.
- A subdomain can be **delegated** to Route 53 with `NS` records while the main domain stays in Cloudflare.
- **ACM** certificates are free and must be in the same region as the ALB.

**Cost**
- NAT Gateways, ALBs and Elastic IPs charge by the hour. Delete them when done, and delete an ASG *before* its instances or it relaunches them.

---

## 🛠️ Assignments

### [Assignment 1 – Custom VPC with public & private subnets](assignment-1/README.md)

Built a VPC from scratch with public and private subnets, an Internet Gateway and NAT Gateway, and three EC2 instances. **Bonus:** a bastion host with SSH ProxyJump into the private instance, and a CloudWatch CPU alarm that emails me via SNS (tested with `stress-ng`).

### [Assignment 2 – Load balancer with Auto Scaling](assignment-2/README.md)

Extended the Assignment 1 VPC across two AZs and put private web servers behind an internet-facing ALB, configured by a user data script. **Bonus:** custom domain `aws.qasimsabir.co.uk` via Route 53, HTTPS with an ACM certificate and HTTP→HTTPS redirect, and an Auto Scaling Group with rolling updates and self-healing.

```
User ──► Route 53 ──► ALB (public subnets, 2 AZs) ──► Target group ──► EC2 + nginx (private subnets)
```

---

## ⏭️ Next

Rebuild both assignments in **Terraform** (module 07) so the whole setup is repeatable.
