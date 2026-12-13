# Wordpress on AWS - Terraform Infrastructure

WordPress running on a single EC2 instance, built with Terraform. This is Assignment 1 of the Terraform module on the CoderCo DevOps bootcamp.

## What it builds

- An Ubuntu 24.04 EC2 instance (`t3.micro`) in the default VPC in `eu-west-2`
- A security group: HTTP (80) open to everyone, SSH (22) open to my IP only, all outbound traffic allowed
- A user data script that installs Apache, PHP and MariaDB, downloads WordPress and writes `wp-config.php` on first boot
- Outputs for the instance ID, public IP, site URL and a ready-to-run SSH command

Everything is tagged with `Project`, `Environment`, `Owner` and `ManagedBy` through `default_tags`, so I only set a `Name` tag on each resource.

```
                 HTTP :80 (anyone)
Browser ───────────────────────────┐
                                   ▼
               ┌──────── Security group ────────┐
  SSH :22 ───▶ │   EC2 - Ubuntu 24.04, t3.micro │
  (my IP only) │                                │
               │   Apache  ──▶  PHP / WordPress │
               │                    │           │
               │                    ▼           │
               │             MariaDB (local)    │
               └────────────────────────────────┘
                        default VPC, eu-west-2
```

## How I approached it

I built the whole thing by hand in the AWS console first, then rebuilt it in Terraform.

Doing it manually first meant I knew what every setting was for before writing any code. After the console build I wrote down every choice I made (region, AMI, instance type, key pair, security group rules, public IP, tags, user data) and that list became my `variables.tf` and `main.tf`.

The console build was tagged `ManagedBy = console` and the Terraform build `ManagedBy = terraform`, so the two are easy to tell apart in the screenshots.

## Repo layout

| File | What's in it |
|---|---|
| `main.tf` | `terraform` block, AWS provider with `default_tags`, the EC2 instance |
| `security.tf` | Security group and its ingress/egress rules |
| `variables.tf` | Inputs: region, project name, environment, owner, instance type, key name, my IP |
| `outputs.tf` | Instance ID, public IP, WordPress URL, SSH command |
| `user_data.sh` | Bootstrap script that installs the LAMP stack and WordPress |
| `.terraform.lock.hcl` | Pins the exact AWS provider version |
| `screenshots/` | Evidence of the build |

`terraform.tfvars`, state files, `.terraform/` and `.pem` files are in `.gitignore`.

## How it works

**Security group.** The two ingress rules are stored as a map in `locals` and created with `for_each`, so adding HTTPS later is one extra line instead of another copy-pasted block. I used the newer `aws_vpc_security_group_ingress_rule` / `egress_rule` resources rather than inline rules.

One thing that caught me out: the console adds an "allow all outbound" rule to new security groups automatically, but Terraform removes it. Without an explicit egress rule the instance can't reach the internet and the install script hangs.

**EC2 instance.** The instance uses a fixed Ubuntu 24.04 AMI ID for `eu-west-2`. I looked at using an `aws_ami` data source with `most_recent = true` instead. The catch is that every time Canonical publishes a new image, Terraform would want to replace the instance, and since the database lives on the instance's disk, that would wipe the site. A pinned ID means the AMI only changes when I decide to change it.

`user_data_replace_on_change = true` is set because user data only runs on first boot. If I edit the script, Terraform rebuilds the instance rather than leaving the old one running with the old setup.

**User data.** `user_data.sh` runs once, as root, through cloud-init. It:

1. Installs Apache, MariaDB, PHP and the PHP extensions WordPress needs
2. Creates a `wordpress` database and a dedicated database user
3. Downloads the latest WordPress into `/var/www/html` (after removing Apache's default `index.html`, which would otherwise be served instead of `index.php`)
4. Fills in the database details in `wp-config.php`
5. Gives ownership of the site files to `www-data`, the user Apache runs as, so WordPress can upload media and install plugins

`set -euxo pipefail` makes the script stop at the first error and log every command, which made debugging much easier. The output ends up in `/var/log/cloud-init-output.log`.

## Running it

You'll need Terraform 1.5+, AWS credentials set up (`aws sts get-caller-identity` should work) and an existing EC2 key pair in `eu-west-2`.

```bash
# your public IP, so only you can SSH in
echo "my_ip_cidr = \"$(curl -s https://checkip.amazonaws.com)/32\"" > terraform.tfvars

terraform init
terraform plan      # expect: 5 to add
terraform apply
```

Give it 3-5 minutes after the apply finishes for the user data script to complete, then open the `wordpress_url` output and go through the WordPress install wizard.

To check on the install:

```bash
ssh -i wordpress-terraform-key.pem ubuntu@<public_ip>
cloud-init status --wait     # should end with "status: done"
```

To tear everything down:

```bash
terraform destroy
```

## Problems I ran into

| What happened | Cause | Fix |
|---|---|---|
| Console build: `apt-get: command not found` in the cloud-init log | Launched with the Amazon Linux AMI (the console default) instead of Ubuntu, so the package manager was `dnf`, not `apt` | Terminated it and relaunched on Ubuntu 24.04 rather than patching the server by hand |
| `terraform plan` failed with an invalid CIDR error on the SSH rule | Left the `YOUR.IP.HERE/32` placeholder in `terraform.tfvars` | Put my real IP in. Traced it back from `each.value.cidr` → `locals` → `var.my_ip_cidr` → tfvars |
| VS Code flagged `vpc_security_group_ids` as "not expected here" | A stray `}` closed the `aws_instance` block early, leaving the rest of the arguments outside it | Removed the extra brace. `terraform fmt` makes this kind of thing easier to spot |
| Plan said 6 to add when I expected 5 | An `aws_vpc "example"` block had come along with code I copied from a docs example | Deleted the block. The next plan showed `1 to destroy`, which is Terraform removing anything that's no longer in the code |
| Browser showed the Apache default page | Browser had cached the page from while the script was still running. `curl -sI http://localhost` on the server returned a 302 to the WordPress installer | Hard refresh |

## Screenshots

### Console build (before Terraform)

![EC2 tags on the console build](screenshots/00-clickops-ec2-tags.png)

### Terraform build

| | |
|---|---|
| `terraform plan` | ![plan](screenshots/01-terraform-plan.png) |
| `terraform apply` and outputs | ![apply](screenshots/02-terraform-apply.png) |
| WordPress site on the instance's public IP | ![site](screenshots/03-wordpress-site.png) |
| WordPress admin dashboard | ![admin](screenshots/04-wordpress-admin.png) |
| EC2 tags showing `ManagedBy = terraform` | ![tags](screenshots/05-ec2-terraform-tags.png) |
| Security group inbound rules | ![sg](screenshots/06-security-group-rules.png) |
| cloud-init finished on the instance | ![cloud-init](screenshots/07-cloud-init-done.png) |
| Second `terraform plan` showing no changes | ![idempotency](screenshots/08-idempotency.png) |

The last one shows Terraform is idempotent: running plan again against what it just built finds nothing to change.

## What I'd change for a real setup

- **The database password is in the user data script.** It shows up in the `terraform plan` output and the cloud-init log. In a real setup I'd keep it in AWS Secrets Manager or SSM Parameter Store and have the instance fetch it at boot.
- **The database lives on the web server.** If the instance is replaced, the site goes with it. Moving the database to RDS would make the instance disposable.
- **No HTTPS.** Next step would be pointing a subdomain of my domain at it and adding a certificate, either with certbot or with an ALB and ACM as I did in the AWS module.
- **Local state.** The state file is on my laptop. For anything shared it should be in an S3 backend with locking.
- **Public IP changes on stop/start.** WordPress stores its own URL in the database, so a new IP breaks the site. An Elastic IP or a DNS name would fix that.
