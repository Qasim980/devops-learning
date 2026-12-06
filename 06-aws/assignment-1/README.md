# AWS Assignment 1 – Custom VPC with Public & Private Subnets

For this assignment I built a custom VPC in AWS from scratch, with a public and private subnet, internet access through an Internet Gateway and NAT Gateway, a bastion host to SSH into the private instance, and CloudWatch monitoring with an alarm. I did everything manually in the console rather than using the "VPC and more" wizard so I'd actually understand how each piece connects.

**Region:** eu-west-2 (London)
**OS:** Amazon Linux 2023
**Instance type:** t3.micro

---

## Architecture

![Architecture diagram](screenshots/aws-assignment-1-architecture.drawio.png)

| Resource | CIDR / IP |
|---|---|
| VPC | `10.0.0.0/16` |
| Public subnet | `10.0.1.0/24` |
| Private subnet | `10.0.2.0/24` |
| NAT Gateway | Elastic IP `13.43.66.18`, private IP `10.0.1.91` |

Here's the VPC resource map showing how it all links together: both subnets in `eu-west-2a`, each with its own route table, `public-rt` going to the Internet Gateway and `private-rt` going to the NAT Gateway.

![VPC resource map](screenshots/ss-vpc-resourcemap.png)

---

## Step 1 – VPC and subnets

I created the VPC using the "VPC only" option with a CIDR of `10.0.0.0/16`.

![VPC](screenshots/ss-vpc.png)

Then I created two subnets inside it, both in `eu-west-2a`:

- `public-subnet` – `10.0.1.0/24`
- `private-subnet` – `10.0.2.0/24`

At this point both subnets are basically the same. What makes one public is the route table, which comes later.

![Public subnet](screenshots/ss-public-subnet.png)
![Private subnet](screenshots/ss-private-subnet.png)

## Step 2 – Internet access

- Created an Internet Gateway and attached it to the VPC
- Allocated an Elastic IP
- Created a NAT Gateway using **Zonal** mode, placed it in `public-subnet`, set connectivity to Public and gave it the Elastic IP

The NAT Gateway has to live in the public subnet because it needs to get out to the internet itself. The private instances send their traffic to the NAT, and the NAT sends it out through the IGW.

![Internet Gateway](screenshots/ss-igw.png)
![NAT Gateway](screenshots/ss-ngw.png)

## Step 3 – Route tables

I created two route tables, added a default route to each, and associated them with their subnets:

| Route table | Default route | Subnet |
|---|---|---|
| `public-rt` | `0.0.0.0/0` → Internet Gateway | `public-subnet` |
| `private-rt` | `0.0.0.0/0` → NAT Gateway | `private-subnet` |

Both also have the `10.0.0.0/16 → local` route that AWS adds automatically, which lets the subnets talk to each other.

![Public route table](screenshots/ss-public-rt.png)
![Private route table](screenshots/ss-private-rt.png)

## Step 4 – Security groups

I only added inbound rules and left outbound as the default. Security groups are stateful, so replies to allowed traffic get back out automatically.

**public-ec2-sg**
- SSH (22) from My IP
- HTTP (80) from My IP

![Public security group](screenshots/ss-public-sg.png)

**bastion-sg**
- SSH (22) from My IP

![Bastion security group](screenshots/ss-bastion-sg.png)

**private-ec2-sg**
- SSH (22) from `bastion-sg` only

For the private instance I used the bastion's security group as the source instead of an IP address. That means anything using `bastion-sg` is allowed in, even if its IP changes, and nothing else can SSH in.

![Private security group](screenshots/ss-private-sg.png)

## Step 5 – EC2 instances

| Instance | Subnet | Private IP | Public IP | Security group |
|---|---|---|---|---|
| Public EC2 | public-subnet | 10.0.1.184 | Yes | public-ec2-sg |
| Bastion EC2 | public-subnet | 10.0.1.235 | Yes | bastion-sg |
| Private EC2 | private-subnet | 10.0.2.245 | None | private-ec2-sg |

When launching each one I changed the network settings from the default VPC to my custom VPC, subnet and security group. Auto-assign public IP was enabled for the public and bastion instances and disabled for the private one.

![EC2 instances](screenshots/ss-ec2-instances.png)

### SSH into the public EC2

![SSH into public EC2](screenshots/ss-sshaccess.png)

### Web access

On the public EC2 I installed nginx so I could test HTTP access from my browser:

```bash
sudo dnf install -y nginx
sudo systemctl enable --now nginx
curl -I http://localhost
```

Loading the public IP in my browser shows the nginx welcome page:

![nginx in browser](screenshots/ss-browseraccess.png)

To check the security group was actually restricting HTTP to my IP, I tried the same address from my phone on mobile data (a different IP). It timed out, which is what I wanted.

<img src="screenshots/Connection%20timed%20out.png" alt="HTTP blocked from another IP" width="250">

---

## Bonus – Bastion host

I set up a separate bastion instance so it's the only way into the private EC2. `private-ec2-sg` only allows SSH from `bastion-sg`.

In the screenshot below:

1. SSH to the bastion works
2. SSH straight to the private EC2's IP (`10.0.2.245`) from my laptop just hangs, because it has no public IP and isn't reachable from the internet
3. Going through the bastion with ProxyJump (`ssh -J`) is the way in

![Bastion and ProxyJump](screenshots/ss-bastion-proxyjump.png)

ProxyJump means my key stays on my laptop and never gets copied onto the bastion. I also set it up in my SSH config so I don't have to type the full command:

```
Host bastion
    HostName <bastion-public-ip>
    User ec2-user
    IdentityFile ~/.ssh/<key>.pem

Host private-ec2
    HostName 10.0.2.245
    User ec2-user
    IdentityFile ~/.ssh/<key>.pem
    ProxyJump bastion
```

## Bonus – CloudWatch monitoring

I enabled detailed monitoring on the public EC2 (Actions → Monitor and troubleshoot → Manage detailed monitoring), which gives 1-minute metrics instead of 5. The Monitoring tab shows CPU, network and CPU credit graphs:

![Monitoring tab](screenshots/ss-monitoring.png)

Then I created a CloudWatch alarm, `public-ec2-high-cpu`:

- Metric: `CPUUtilization` for the public EC2
- Statistic: Average, period 1 minute
- Condition: `>= 70` for 1 datapoint
- Action: email notification through an SNS topic

To test it, I ran a stress test on all CPU cores for 5 minutes:

```bash
sudo dnf install -y stress-ng
stress-ng --cpu 0 --timeout 300
```

CPU spiked to 100%, past the 70% line, and the alarm went into "In alarm" (the red strip on the timeline). I got the email alert, and it went back to OK once the test finished.

![CloudWatch alarm](screenshots/ss-cloudwatchalarm.png)

---

## Issues I ran into

I hit a few problems along the way:

- **No subnet option when creating the NAT Gateway.** The console now defaults to a new "Regional" mode that doesn't use a subnet, so I had to switch it to Zonal.
- **No route or subnet options when creating a route table.** You can't set them when you create it. You add them afterwards from the Routes and Subnet associations tabs.
- **I couldn't find "My IP" in the security group.** I'd put my rules under outbound by mistake. Once I moved them to inbound, the option was there.
- **My public security group wasn't showing as a source for the private one.** The new security group form had defaulted back to the default VPC, and changing it to my VPC fixed it.
- **`apt` didn't work.** I was on Amazon Linux, which uses `dnf` instead.
- **I could SSH in but couldn't load the site in my browser.** nginx wasn't installed or running yet. After that, my browser kept trying `https://`, so I had to type `http://` myself.
- **The CloudWatch agent setup showed "SSM Agent: Inactive".** The instance doesn't have an IAM role allowing it to talk to Systems Manager, so I left the agent as a next step.

---

## What I'd improve

- Use multiple Availability Zones with a NAT Gateway in each, because right now everything is in one AZ, which is a single point of failure
- Replace the bastion with AWS Systems Manager Session Manager so there's no SSH port open at all
- Add an IAM role and install the CloudWatch agent to get memory and disk usage, which aren't included by default
- Use separate key pairs for each instance instead of one for everything
- Rebuild the whole thing in Terraform so it's repeatable

---

## Cleanup

Once finished, I deleted the NAT Gateway, released the Elastic IP, stopped the EC2 instances and removed the CloudWatch alarm and SNS topic to avoid charges. I will keep the VPC, subnets, route tables, Internet Gateway and security groups so I can reuse them for Assignment 2.
