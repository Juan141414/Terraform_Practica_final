#!/bin/bash

set -e

echo "Starting full deployment..."

echo "Applying Terraform..."
cd Terraform
terraform apply -auto-approve

echo ">>> Copying new private key into ~/.ssh"
cp JuanWordpress-key.pem ~/.ssh/JuanWordpress-key.pem
chmod 600 ~/.ssh/JuanWordpress-key.pem
echo "Key copied and permissions set."

echo "Waiting 30 seconds for EC2 instances to finish booting..."
sleep 30

echo "Running Ansible with dynamic inventory..."
cd ../ansible
ansible-playbook playbooks/site.yml
cd ..

echo "Deployment completed successfully!"
