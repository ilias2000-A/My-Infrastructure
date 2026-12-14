# Architecture

Planned setup for `lab.iliasali.co.uk` in `us-east-1`. It has not been deployed.

```mermaid
flowchart LR
    client([Internet client])
    operator[Operator workstation<br/>Docker and Terraform]

    subgraph AWS["AWS account - us-east-1"]
        dns[(Route 53 public zone<br/>lab.iliasali.co.uk)]
        cert[ACM certificate<br/>DNS validated]
        ecr[(Amazon ECR<br/>immutable tags<br/>scan on push)]
        cw[(CloudWatch<br/>Logs and Container Insights)]
        state[(S3 Terraform state<br/>versioned and encrypted<br/>state locking)]
        api[AWS control plane]
        target[ALB target group<br/>IP targets<br/>health check /healthz]

        subgraph VPC["VPC - 10.40.0.0/16"]
            igw[Internet Gateway]

            subgraph AZ1["Availability Zone 1"]
                subgraph PUB1["Public subnet"]
                    alb[Internet-facing ALB<br/>HTTP 80 redirects to HTTPS 443<br/>TLS termination]
                    nat1[NAT Gateway 1]
                end
                subgraph PRIV1["Private subnet"]
                    task1[ECS Fargate task 1<br/>no public IP<br/>port 8000]
                end
            end

            subgraph AZ2["Availability Zone 2"]
                subgraph PUB2["Public subnet"]
                    nat2[NAT Gateway 2]
                end
                subgraph PRIV2["Private subnet"]
                    task2[ECS Fargate task 2<br/>no public IP<br/>port 8000]
                end
            end
        end

        service[ECS cluster and service<br/>2 tasks initially; scale 2-6<br/>CPU target 60%]
        taskdef[Task definition<br/>256 CPU; 512 MiB<br/>non-root; read-only filesystem]
        execrole[Task execution role<br/>ECR pull and log delivery]
    end

    client -->|DNS lookup| dns
    dns -->|A alias| alb
    client -->|HTTP 80 or HTTPS 443| alb
    cert -.->|certificate on HTTPS listener| alb
    cert -.->|DNS validation records| dns
    alb -->|HTTP 8000| target
    target -->|ALB security group only| task1
    target -->|ALB security group only| task2

    service -->|runs| task1
    service -->|runs| task2
    service -->|uses| taskdef
    execrole -.->|permissions| taskdef

    operator -->|build and push image| ecr
    operator -->|Terraform changes| api
    operator -->|remote state| state
    operator -->|sets image URI| taskdef
    task1 -.->|pull image through NAT| nat1
    task2 -.->|pull image through NAT| nat2
    task1 -.->|application logs through NAT| nat1
    task2 -.->|application logs through NAT| nat2
    nat1 --> igw
    nat2 --> igw
    igw -->|outbound internet egress| ecr
    igw -->|log delivery| cw
    service -->|Container Insights| cw
```

## Network and access

- The ALB spans both public subnets. Its security group accepts public IPv4
  traffic on ports 80 and 443; port 80 is only used to redirect to HTTPS.
- ECS tasks run across the private subnets with no public IPs. Their security
  group accepts port 8000 only from the ALB security group.
- Each private subnet sends outbound traffic through its same-AZ NAT gateway.
  Tasks use this route to pull images from ECR and send logs to CloudWatch; no
  VPC endpoints are configured.
- ACM validates the certificate through Route 53. The app's A record points to
  the ALB.
- The task execution role lets ECS pull images and write logs. Tasks don't have
  a separate application IAM role.
- `bootstrap/state` creates the S3 bucket used for Terraform state. The bucket
  has versioning and encryption enabled, requires TLS, and supports state
  locking.
