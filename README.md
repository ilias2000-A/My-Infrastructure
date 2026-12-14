# Production-style ECS application

This repository contains a small HTTP application and Terraform for running it
on AWS ECS Fargate. The stack provisions a VPC across two Availability Zones,
public and private subnets, one NAT gateway per zone, an internet-facing
Application Load Balancer, an ACM-managed TLS certificate, Route 53 DNS, ECR,
CloudWatch logs, and an autoscaling ECS service. The application tasks have no
public IP address and accept traffic only from the load balancer.

The application returns `{"status":"ok"}` from `/` and provides `/healthz` for
load-balancer and container health checks.

See the [architecture diagram](docs/architecture.md) for request flow, network
boundaries, and AWS service integrations.

## Requirements

- Docker
- Terraform 1.10 or later
- AWS CLI v2 with credentials authorized to create the resources in this stack
- An existing **public Route 53 hosted zone** for a domain you control

The AWS account and region must be able to create Fargate tasks, NAT gateways,
an Application Load Balancer, and ACM certificates. NAT gateways and the load
balancer incur ongoing charges; review the plan and AWS pricing before applying.

## Configure and deploy

1. Create a versioned, encrypted S3 bucket for Terraform state. The bootstrap
   configuration uses local state, so keep its state file secure:

   ```sh
   cd bootstrap/state
   terraform init
   terraform apply \
     -var='bucket_name=globally-unique-state-bucket-name' \
     -var='aws_region=us-east-1'
   cd ../..
   ```

2. Copy `terraform.tfvars.example` to `terraform.tfvars`. Set `app_domain` to a
   hostname in the hosted zone, set `route53_zone_id`, and keep `container_image`
   pointed at the example's `:initial` tag for the first deployment. Choose the
   AWS region and project name you want to use.

3. Configure the root Terraform state backend with the bucket from step 1:

   ```sh
   terraform init \
     -backend-config='bucket=globally-unique-state-bucket-name' \
     -backend-config='key=production/infrastructure-demo.tfstate' \
     -backend-config='region=us-east-1' \
     -backend-config='use_lockfile=true'
   ```

   If Terraform has already been initialized locally, add `-migrate-state` to
   this command to migrate the state into S3.

4. Create the immutable ECR repository before pushing the first image:

   ```sh
   terraform apply -target=aws_ecr_repository.app
   ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
   REGION=us-east-1
   REPOSITORY="$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com/infrastructure-demo"
   aws ecr get-login-password --region "$REGION" |
     docker login --username AWS --password-stdin "$ACCOUNT_ID.dkr.ecr.$REGION.amazonaws.com"
   docker build --platform linux/amd64 -t "$REPOSITORY:initial" .
   docker push "$REPOSITORY:initial"
   ```

   Keep `REGION`, the project name, and image tag consistent with your
   `terraform.tfvars`. The ECR repository uses immutable tags.

5. Apply the full stack. ACM DNS validation can take several minutes:

   ```sh
   terraform plan -out=tfplan
   terraform apply tfplan
   terraform output application_url
   ```

   Terraform creates a Route 53 alias for the application after the certificate
   has been validated. Verify the resulting URL with `curl`.

## GitHub Actions deployments

The workflow runs the unit tests and builds the image for pull requests and
pushes to `main`. Once deployment is enabled, a push to `main` also publishes
the image to ECR using the commit SHA as its immutable tag, then runs Terraform
to update ECS. The Terraform plan and apply run in the `production` GitHub
environment.

Before enabling deployments, complete the initial setup in **Configure and
deploy** above. The state bucket and ECR repository must exist, and Terraform
must already be managing the stack.

Configure these GitHub Actions variables:

| Variable | Value |
| --- | --- |
| `AWS_ROLE_ARN` | ARN of the IAM role the workflow assumes with GitHub OIDC |
| `AWS_REGION` | AWS region for the application |
| `TF_STATE_BUCKET` | Existing S3 state bucket |
| `TF_STATE_KEY` | Terraform state object key |
| `TF_STATE_REGION` | Region where the state bucket was created |
| `PROJECT_NAME` | Same project name as the Terraform stack and ECR repository |
| `APP_DOMAIN` | Application hostname in the public hosted zone |
| `ROUTE53_ZONE_ID` | ID of the public hosted zone |
| `DEPLOY_ENABLED` | Set to `true` after setup; leave unset to run CI only |

Set up the GitHub `production` environment to allow deployments from `main`;
add required reviewers if deployments need manual approval. In AWS, configure
the GitHub OIDC provider and restrict the role trust policy to this repository
and the `production` environment (`repo:ilias2000-A/My-Infrastructure:environment:production`).
The role needs ECR image-push access, access to the configured Terraform state
and lock file, and permission to manage the AWS resources in this stack. The
workflow uses short-lived OIDC credentials rather than stored AWS access keys.

ECS uses the Terraform deployment circuit breaker to roll back a failed
deployment after health checks fail.

## Security and operations

- Port 80 redirects to HTTPS; the ALB uses a TLS 1.2/1.3 security policy.
- ECS tasks run as a non-root user, with a read-only root filesystem, no public
  IP, and no inbound access except from the ALB security group.
- ECR scans images on push and expires older images; CloudWatch logs have
  configurable retention (30 days by default).
- The ECS service starts with two tasks and scales on average CPU utilization.
- Terraform state contains infrastructure metadata. Keep it in the encrypted,
  versioned S3 backend and restrict access to authorized operators.

This is a production-oriented baseline, not a substitute for workload-specific
review. Before production use, pin the base image by digest, add application
authentication and monitoring/alerting appropriate to the service, and review
account-level controls, backup, incident response, and cost requirements.
