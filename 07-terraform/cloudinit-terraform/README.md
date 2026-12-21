# cloudinit-terraform

Deploy a fully configured NGINX web server on AWS EC2 using **Terraform** and **cloud-init** — with zero manual steps after `terraform apply`.

Terraform builds the infrastructure. cloud-init configures the inside of the server on first boot. Together, the instance comes online already serving a custom web page.

---

## What This Project Demonstrates

- How Terraform passes configuration to EC2 using `user_data`
- How cloud-init automates server setup on first boot (packages, files, services)
- How `templatefile()` injects Terraform variables into a cloud-init file
- Clean Terraform structure: variables, outputs, data sources and default tags
- A repeatable deployment: `destroy` → `apply` rebuilds an identical working server

---

## How It Works

```mermaid
flowchart LR
    A[terraform apply] --> B[AWS API<br/>launch EC2 with user_data]
    B --> C[EC2 instance boots]
    C --> D[cloud-init reads user_data<br/>from instance metadata service]
    D --> E[apt update<br/>install NGINX]
    E --> F[write custom index.html]
    F --> G[enable + start NGINX]
    G --> H[Web page live on port 80]
```

1. **`terraform apply`** reads `cloud-init.yaml`, fills in variables with `templatefile()`, and sends the result to AWS as the instance's `user_data`.
2. **AWS** launches the EC2 instance and stores the user data. AWS does not read or run it.
3. **On first boot**, cloud-init (pre-installed on Ubuntu) fetches the user data from the instance metadata service (`169.254.169.254`).
4. cloud-init sees the `#cloud-config` header and runs each module: update packages, install NGINX, write the web page, start the service.
5. cloud-init records that it has run for this instance, so it **does not run again** on reboots.

---

## Project Structure

```
cloudinit-terraform/
├── providers.tf        # Terraform + AWS provider config, default tags
├── variables.tf        # Configurable inputs (region, instance type, project name, IP, key)
├── main.tf             # AMI lookup, security group, EC2 instance with user_data
├── outputs.tf          # Public IP, website URL, SSH command
├── cloud-init.yaml     # First-boot configuration (templated by Terraform)
├── terraform.tfvars    # My personal values — git-ignored
├── .gitignore
├── screenshots/
└── README.md
```

---

## Prerequisites

- An AWS account with credentials configured (`aws configure`)
- Terraform >= 1.5
- An existing EC2 key pair in `eu-west-2`

---

## Deploy

1. Clone the repo:
   ```bash
   git clone https://github.com/Qasim980/cloudinit-terraform.git
   cd cloudinit-terraform
   ```

2. Create `terraform.tfvars`:
   ```hcl
   my_ip    = "<your-public-ip>/32"   # find it at https://checkip.amazonaws.com
   key_name = "<your-key-pair-name>"
   ```

3. Run:
   ```bash
   terraform init
   terraform fmt
   terraform validate
   terraform plan
   terraform apply
   ```

4. Wait **2–3 minutes** for cloud-init to finish, then open the `website_url` output in your browser.

---

## Verify

SSH in using the `ssh_command` output, then:

```bash
cloud-init status --long                          # should show: status: done
sudo tail -n 30 /var/log/cloud-init-output.log    # NGINX install + runcmd output
cat /var/www/html/index.html                      # project name filled in by templatefile()
systemctl status nginx                            # active (running), enabled
```

### Proving "no manual steps"

```bash
terraform destroy
terraform apply
```

The new instance comes online serving the same page with no SSH or manual configuration.

---

## Screenshots

### 1. Terraform plan
![Terraform plan](screenshots/01-terraform-plan.png)

### 2. Terraform apply and outputs
![Terraform apply](screenshots/02-terraform-apply-outputs.png)

### 3. Custom web page served by NGINX
![Custom page](screenshots/03-nginx-custom-page.png)

### 4. cloud-init status
![cloud-init status](screenshots/04-cloud-init-status.png)

### 5. cloud-init output log
![cloud-init log](screenshots/05-cloud-init-log.png)

### 6. Templated page on the server
![templatefile result](screenshots/06-templatefile-result.png)

### 7. NGINX service running
![NGINX service](screenshots/07-nginx-service.png)

### 8. User data attached in AWS
![User data in AWS](screenshots/08-aws-user-data.png)

### 9. Rebuild test — no manual steps
![Rebuild test](screenshots/09-rebuild-no-manual-steps.png)

### 10. Clean-up
![Terraform destroy](screenshots/10-terraform-destroy.png)

---

## Issues I Hit

### SSH timed out, but the website loaded

```
ssh: connect to host ... port 22: Operation timed out
```

**How I narrowed it down:**
- `Operation timed out` means packets were being silently dropped — a network/firewall issue, not a key problem (that would be `Permission denied`).
- The website loaded on port 80, which proved the instance, public IP, routing and cloud-init were all fine.
- That left only the **port 22 security group rule**.

**Cause:** the IP in `terraform.tfvars` didn't match my current public IP.

**Fix:** updated `my_ip` with the IP from `checkip.amazonaws.com` and ran `terraform apply`. Terraform updated the security group **in place** — no instance replacement needed, because `user_data` hadn't changed.

**Lesson:** use what *does* work to rule out layers, then focus on what's left.

---

## Clean Up

```bash
terraform destroy
```

---

## What I'd Do Next

- Move security group rules into separate `aws_vpc_security_group_ingress_rule` resources (current AWS provider best practice)
- Store Terraform state remotely in S3 with state locking
- Add HTTPS with a domain and certificate
- Build a pre-baked image with Packer so boot is faster and doesn't depend on downloading packages
