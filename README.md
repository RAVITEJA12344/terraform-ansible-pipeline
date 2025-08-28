# Terraform + Ansible CI: Amazon Linux (c8.local) & Ubuntu 21.04 (u21.local)

This project provisions two EC2 instances and configures them with Ansible via GitHub Actions.

## Requirements
- AWS account + IAM user with EC2 & VPC privileges
- GitHub repository with the following **secrets**:
  - `AWS_ACCESS_KEY_ID`
  - `AWS_SECRET_ACCESS_KEY`
  - `AWS_REGION`
  - `SSH_PRIVATE_KEY` (private key that matches `terraform.public_key`)
- Terraform 1.5+ (locally, if running outside CI)

## What it does
1. **Terraform** creates:
   - `c8.local` (Amazon Linux 2) in the `frontend` security group (HTTP/22 open)
   - `u21.local` (Ubuntu 21.04) in the `backend` security group
   - Security rule: backend opens **19999/tcp** only to the frontend SG
   - A dynamic **Ansible inventory** (`terraform/inventory.ini`) with proper groups and SSH users
2. **Ansible** applies:
   - Common: **disable SELinux** (RHEL/Amazon) and **disable firewalld** if present
   - Frontend: install & configure **Nginx** reverse proxy to backend's `:19999`
   - Backend: install **Netdata** from Ubuntu repos and expose on `0.0.0.0:19999`

## Run locally (optional)
```bash
cd terraform
terraform init && terraform apply -auto-approve
cd ../ansible
ansible-playbook -i ../terraform/inventory.ini playbook.yml
```

## Notes
- Ubuntu 21.04 (hirsute) is EOL. AMI lookup may fail in some regions. If so, switch to an available region or update the AMI filter to a specific AMI ID.
- Nginx proxies to the backend private IP provided by Terraform to avoid hairpin to public IP.
- The playbook avoids failing if SELinux/firewalld are absent.
