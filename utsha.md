# Project Technical Audit Report

**Project:** DevOps Engineer Candidate Assessment  
**Owner:** Md Rayhan Sarker  
**Repository:** https://github.com/md-rayhan-sarker/devops-engineer-assessment  
**Audit date:** 2026-11-27  
**Purpose:** Read-only technical audit of the existing implementation

## Executive Summary

The repository contains a substantial implementation of the DevOps assessment. The application, Docker packaging, local observability stack, Kubernetes manifests, Terraform configuration, GitHub Actions workflows, Linux health automation, and documentation are all represented by real files.

Local verification was stronger than cloud verification:

- Python application tests passed: 8 tests.
- Application coverage: 98.73%.
- Ruff lint passed.
- Docker final image built successfully and passed an `/health` smoke test.
- Docker Compose services were started and verified.
- Prometheus targets for the app, cAdvisor, and Node Exporter were `up`.
- Grafana datasources and three dashboards were provisioned and discoverable through the API.
- Loki successfully returned app JSON log entries.
- Terraform provider initialization and `terraform validate` passed.
- A kind cluster successfully deployed 2 replicas, completed a rolling update, and completed rollback.
- The GitHub repository was published as public.
- GitHub Actions build-push logic was dispatched successfully, but deployment remains blocked by missing AWS variables.

The main remaining areas are real AWS infrastructure/deployment, dashboard screenshots, and account-specific cloud evidence.

Overall estimated compliance: approximately 80–85%, with most missing items being AWS account setup and visual/operational evidence rather than absent source configuration.

# 1. Application Audit

## Technology

- Language: Python 3.12
- Web framework: FastAPI
- ASGI server: Uvicorn
- Metrics library: `prometheus-client`
- Test framework: Pytest
- Coverage tool: pytest-cov
- Linter: Ruff

## Main Source Files

### `app/main.py`

Defines:

- `Settings`, loading configuration from environment variables.
- `JsonFormatter`, emitting structured JSON logs.
- Prometheus request, error, and latency metrics.
- A FastAPI application and lifespan lifecycle.
- HTTP middleware that measures and records every request.
- The three application routes.

Environment variables:

- `PORT`, default `8080`.
- `LOG_LEVEL`, default `INFO`.
- `ENVIRONMENT`, default `local`.
- `APP_VERSION`, default `dev`.

### `app/__main__.py`

Starts Uvicorn with:

- Host `0.0.0.0`.
- Configured port.
- JSON logging.
- Disabled access-log duplication.
- A 10-second graceful shutdown period.

### `app/healthcheck.py`

Calls `http://127.0.0.1:${PORT}/health` with a two-second timeout and exits successfully only when HTTP status is 200.

### `app/__init__.py`

Marks `app/` as a Python package.

## Endpoint Status

| Endpoint | Status | Behavior |
|---|---|---|
| `GET /` | Implemented | Returns message, running status, and application version |
| `GET /health` | Implemented | Returns `{"status":"ok"}` |
| `GET /metrics` | Implemented | Returns Prometheus text metrics |

## Metrics

The application exposes:

- `http_requests_total{method,path,status}`
- `http_request_errors_total{method,path}`
- `http_request_duration_seconds`

The latency metric is a Prometheus histogram with buckets from 5 ms to 5 seconds.

Route labels use the route template. Unknown routes use `path="unmatched"`, which prevents unlimited label cardinality from scanner URLs.

## Structured JSON Logging

The custom JSON formatter adds:

- UTC timestamp
- Lowercase log level
- Logger name
- Message
- Optional structured fields
- Exception text when present

This is suitable for Loki parsing.

## Graceful Shutdown

Uvicorn runs in exec form in the Docker container and receives SIGTERM as PID 1. Uvicorn stops accepting new connections, waits for in-flight requests, and runs the FastAPI lifespan shutdown handler.

## Request Flow

1. A client sends an HTTP request to port 8080.
2. Docker or Kubernetes forwards it to Uvicorn.
3. Uvicorn passes it to FastAPI.
4. Middleware records timing and status.
5. FastAPI executes the route or returns an error.
6. Middleware increments request/error counters and observes latency.
7. Middleware emits a JSON request log.
8. Prometheus scrapes `/metrics`.
9. Alloy collects the container log and forwards it to Loki.

## Tests

`tests/test_app.py` covers:

- Root endpoint
- Health endpoint
- Metrics exposure
- Bounded unknown-route labels
- 5xx error counting
- Environment settings
- JSON formatter
- Lifespan startup/shutdown behavior

Verified evidence:

- 8 tests passed.
- 98.73% application coverage.
- Coverage threshold is configured at 85%.
- Ruff passed.

# 2. Docker and Containerization

## Dockerfile

`Dockerfile` uses:

- A pinned Alpine/Python base: `python:3.12.8-alpine3.21`.
- A separate builder stage.
- `--no-cache-dir` and a `/install` dependency prefix.
- A runtime stage containing only installed packages and application code.
- OCI labels.
- Fixed UID/GID `10001`.
- `USER 10001:10001`.
- Port `8080`.
- Docker `HEALTHCHECK`.
- Exec-form entrypoint.

The Dockerfile is multi-stage and reasonably efficient. Pinning the base to a digest would provide stronger reproducibility, but a version tag is still a valid pin for this assessment.

## `.dockerignore`

The file excludes:

- `.git`
- `.github`
- Virtual environments
- Python caches
- Coverage output
- Terraform
- Kubernetes
- Logs

## Docker Compose Application

`docker-compose.yml` configures:

- Image build
- Image name `devops-task:local`
- Container name `devops-task-app`
- Port `8080:8080`
- Unbuffered Python environment variables
- `unless-stopped` restart policy
- Read-only root filesystem
- `/tmp` tmpfs
- All Linux capabilities dropped
- No-new-privileges security option
- Healthcheck
- 128 MB memory limit
- 64 MB memory reservation
- 0.50 CPU limit
- 0.10 CPU reservation
- 15-second graceful stop period

Docker Compose is useful for one-host local execution. It does not provide Kubernetes-style replica reconciliation or rolling deployment behavior.

## Final Image

A final image named `devops-task:final` was built successfully.

Measured size:

- 97,624,830 bytes
- Approximately 97.6 MB

A temporary container started from this image and `/health` returned `{"status":"ok"}`.

# 3. GitHub Actions and CI/CD

## Pull Request Workflow

`.github/workflows/pull-request.yml` contains:

- Python setup
- Dependency installation
- Ruff lint
- Pytest coverage
- Coverage XML artifact upload
- Hadolint Dockerfile lint
- ShellCheck
- Docker build
- Trivy image scan
- Failure on CRITICAL Trivy vulnerabilities

The workflow is syntactically valid and has no VS Code workflow diagnostics.

Full Pull Request execution was not available in the local audit evidence.

## Main Workflow

`.github/workflows/deploy.yml` contains:

- Push-to-`main` trigger
- Manual dispatch trigger
- Docker Buildx setup
- AMD64 and ARM64 builds
- GHA BuildKit cache
- GHCR login
- Commit SHA tag
- Semantic run-number tag
- AWS OIDC credential action
- AWS SSM deployment command
- Health smoke-test polling
- Previous-image rollback script

Required GitHub repository variables:

- `AWS_DEPLOY_ROLE_ARN`
- `AWS_REGION`
- `EC2_INSTANCE_ID`

A manual workflow run showed:

- `build-push` passed.
- `deploy` failed in the AWS-variable preflight step.
- All three AWS variables were missing.

## Pull Request Sequence

1. GitHub checks out the PR code.
2. Python dependencies are installed.
3. Ruff runs.
4. Pytest runs with coverage enforcement.
5. Hadolint checks the Dockerfile.
6. ShellCheck checks shell scripts.
7. Docker builds the image.
8. Trivy checks for CRITICAL vulnerabilities.
9. The PR fails if any gate fails.

## Push-to-main Sequence

1. GitHub Actions checks out `main`.
2. It builds AMD64 and ARM64 images.
3. It pushes immutable and semantic tags to GHCR.
4. It assumes an AWS role through OIDC.
5. It sends the deployment script to EC2 using SSM.
6. EC2 pulls and starts the new image.
7. The script repeatedly checks `/health`.
8. A failure restores the previous Docker image.

## Automated vs Manual

Automated:

- Tests
- Lint
- Coverage
- Hadolint
- ShellCheck
- Container build
- Vulnerability scan
- Multiarch build
- Registry push
- SSM deployment command
- Smoke test
- Scripted rollback

Still manual or external:

- AWS account login
- OIDC IAM role creation
- EC2 instance creation
- Repository variable configuration
- S3 state bucket creation
- Final Terraform apply
- Dashboard screenshots
- AWS destruction evidence

# 4. AWS and Terraform

## Terraform Files

| File | Purpose |
|---|---|
| `terraform/versions.tf` | Terraform/provider version constraints |
| `terraform/variables.tf` | AWS region, environment, instance type, and image |
| `terraform/backend.tf` | S3 backend settings |
| `terraform/backend.hcl.example` | Local backend configuration template |
| `terraform/main.tf` | EC2 and supporting resources |
| `terraform/outputs.tf` | Public IP, health URL, log group |
| `terraform/user_data.sh.tftpl` | EC2 Docker bootstrap |
| `terraform/.terraform.lock.hcl` | Provider dependency lock |

## AWS Resources Created by Terraform

- EC2 instance
- Default VPC lookup
- Default subnet lookup
- Amazon Linux 2023 AMI lookup
- Security group
- CloudWatch log group
- IAM role
- IAM policy
- IAM EC2 instance profile
- Encrypted 20 GB gp3 root volume
- Public IP association
- IMDSv2 requirement

The code uses the default VPC, which is explicitly allowed by the assessment.

## Security Group

Exposes:

- TCP port `8080` from `0.0.0.0/0`

Does not expose SSH. SSM is used instead of public SSH access.

## IAM Permissions

EC2 instance IAM permissions include:

- CloudWatch log stream creation
- CloudWatch log event delivery
- ECR authorization
- ECR image metadata and download

No static AWS access key is included.

A stronger EC2 deployment would also add Amazon SSM managed-instance permissions if the AMI does not already receive them through the chosen setup.

## EC2 Bootstrap

EC2 user data:

- Updates packages.
- Installs Docker.
- Installs the CloudWatch agent package.
- Enables Docker.
- Removes an existing app container.
- Starts the application container.
- Configures a read-only Docker filesystem.
- Drops capabilities.
- Sends container logs to CloudWatch Logs.
- Uses AWS log stream `app`.

## S3 Remote State

`terraform/backend.tf` uses:

- S3 backend
- Encryption
- `use_lockfile`
- Partial backend configuration

The bucket is not created by Terraform. It must be created before `terraform init`, and its name/key must be supplied through local backend configuration.

## Terraform Commands

- `terraform init`: initializes backend and downloads providers.
- `terraform fmt`: formats HCL.
- `terraform validate`: validates syntax and provider schemas.
- `terraform plan`: shows planned infrastructure changes.
- `terraform apply`: creates or updates infrastructure.
- `terraform destroy`: removes resources.

Verified evidence:

- AWS provider `hashicorp/aws v5.100.0` initialized successfully.
- Formatting passed.
- `terraform validate` passed.
- No AWS plan or apply was run.
- No AWS resources were verified.

## AWS Cost Risks

Potential charges include:

- EC2 compute
- gp3 root storage
- Public IPv4 address, depending on current AWS pricing
- CloudWatch Logs ingestion and storage
- Data transfer
- S3 state storage
- NAT gateways or load balancers if later added

An EC2-only staging solution is likely inexpensive relative to EKS, ECS, or NAT-heavy architecture, but actual usage should determine the cost.

# 5. Kubernetes

## Manifest Inventory

| File | Purpose |
|---|---|
| `k8s/namespace.yaml` | Creates `devops-task` namespace |
| `k8s/configmap.yaml` | Port, log level, and environment |
| `k8s/secret.yaml` | Deployment-time secret placeholder |
| `k8s/deployment.yaml` | Application Deployment |
| `k8s/service.yaml` | ClusterIP Service |
| `k8s/ingress.yaml` | Local nginx ingress |
| `k8s/hpa.yaml` | CPU HPA |

## Deployment

The Deployment has:

- 2 replicas
- Revision history of 5
- `RollingUpdate` strategy
- `maxUnavailable: 0`
- `maxSurge: 1`
- Liveness probe on `/health`
- Readiness probe on `/health`
- CPU/memory requests
- CPU/memory limits
- Non-root UID `10001`
- Read-only root filesystem
- Privilege escalation disabled
- All capabilities dropped

## Pod Resource Configuration

Requests:

- CPU: `100m`
- Memory: `64Mi`

Limits:

- CPU: `500m`
- Memory: `128Mi`

## Service

The ClusterIP Service exposes port `80` and forwards to the pod's named port `http`, mapped to container port `8080`.

## Ingress

The Ingress:

- Uses `ingressClassName: nginx`
- Routes host `devops-task.local`
- Forwards `/` to the ClusterIP service

It requires an ingress controller to function.

## Secret

The Secret manifest contains no real secret value.

The intended deployment command creates it at runtime:

```bash
kubectl -n devops-task create secret generic devops-task-secret \
  --from-literal=APP_VERSION=1.0.0
```

This is preferable to committing credentials.

## HPA

The HPA:

- Uses CPU utilization
- Targets 70%
- Has minimum 2 replicas
- Has maximum 5 replicas

Metrics Server must be installed for CPU metrics.

## Kind Verification

A kind cluster named `rayhan-assessment` was created.

Verified:

- Namespace created
- Deployment reached 2/2 available replicas
- 2 Pods ran successfully
- Rolling update from `devops-task:local` to `devops-task:local-v2` completed
- Rollout history showed revisions
- `kubectl rollout undo` completed
- 2 Pods ran after rollback
- Final image was `devops-task:local`

Both local tags had the same underlying image ID, so this demonstrated rollout mechanics but not a real application-code difference.

Metrics Server and nginx ingress controller were not verified as installed.

## Docker Compose vs Kubernetes

Docker Compose manages containers on a local Docker host.

Kubernetes manages Pods across a cluster and reconciles desired state.

Kind provides Kubernetes locally without an EKS/GKE/AKS managed cluster.

# 6. Monitoring and Observability

## Mandatory Components

All six mandatory components exist in the monitoring overlay:

1. Prometheus
2. Grafana
3. Loki
4. Grafana Alloy
5. Node Exporter
6. cAdvisor

## Prometheus

Prometheus scrapes:

- `app:8080/metrics`
- `node-exporter:9100/metrics`
- `cadvisor:8080/metrics`

Retention:

- 15-day time retention
- 2 GB size cap

Verified active targets:

- App: `up`
- cAdvisor: `up`
- Node Exporter: `up`

## Grafana

Grafana is the only published monitoring service:

- `127.0.0.1:3000`

It has provisioned:

- Prometheus datasource
- Loki datasource
- Application dashboard
- Host dashboard
- Containers dashboard

Grafana credentials come from environment variables.

No screenshots are present in the repository.

## Loki

Loki uses:

- Filesystem chunk storage
- TSDB schema
- 7-day retention
- Compactor retention
- Structured metadata support

App log queries returned JSON request entries.

One earlier `/ready` response was `503`, although Loki label/query APIs were working. Loki should receive a final successful `/ready` verification in the evidence before being declared fully healthy.

## Grafana Alloy

Alloy:

- Reads the Docker socket
- Discovers Compose containers
- Creates `container` and `service` labels
- Collects stdout/stderr
- Parses app JSON
- Adds `level` as a label
- Stores path, method, status, and duration as structured metadata
- Sends logs to Loki

The Docker socket mount is a security-sensitive host privilege.

## Node Exporter

Node Exporter:

- Uses host `/` at `/host`
- Uses host PID namespace
- Exposes host CPU, memory, filesystem, network, and related metrics

## cAdvisor

cAdvisor:

- Reads Docker metadata
- Reads container runtime and host state
- Exposes CPU and memory metrics
- Supports memory-use-versus-limit comparison

## Alerting Rules

The mounted rule file includes:

| Alert | Threshold | Duration |
|---|---:|---:|
| AppInstanceDown | `up == 0` | 1 minute |
| AppHighErrorRate | 5xx ratio above 5% | 5 minutes |
| AppHighLatencyP95 | p95 above 500 ms | 10 minutes |
| HostDiskUsageHigh | Disk above 80% | 15 minutes |
| ContainerMemoryNearLimit | Memory above 90% of limit | 5 minutes |

A second, more detailed root `alerts.yml` includes host CPU and annotation text, but the monitoring Compose overlay mounts `observability/prometheus/rules/alerts.yml`.

No Alertmanager routing or notification integration is implemented.

## Metrics Data Flow

```text
FastAPI /metrics
       ↓
Prometheus
       ↓
Grafana

Node Exporter
       ↓
Prometheus
       ↓
Grafana

cAdvisor
       ↓
Prometheus
       ↓
Grafana
```

## Logging Data Flow

```text
Container stdout/stderr
       ↓
Grafana Alloy
       ↓
Loki
       ↓
Grafana
```

# 7. Linux Automation

## `scripts/system_health.sh`

The script:

- Uses `set -euo pipefail`.
- Supports `--help`.
- Supports `--json`.
- Supports `--disk`, `--cpu`, and `--mem`.
- Validates thresholds.
- Reads `/proc/stat` for CPU usage.
- Reads `/proc/meminfo` for memory usage.
- Uses `df` for mounted filesystems.
- Uses `uptime` for load average.
- Uses `ps` for top memory processes.
- Writes timestamped records.
- Supports JSON escaping.
- Supports exit codes 0, 1, and 2.
- Rotates logs above 10 MiB.

## Exit Codes

- `0`: healthy
- `1`: warning threshold exceeded
- `2`: critical usage, invalid arguments, or fatal error

A critical state is represented as 95% or above.

## systemd

`system-health.service`:

- Runs the script once.
- Logs into `/var/log/system_health/health_log.txt`.

`system-health.timer`:

- Starts one minute after boot.
- Runs every five minutes.
- Persists across missed activations.

This satisfies the cron/systemd alternative requirement.

# 8. Documentation

## README Strengths

The README documents:

- Prerequisites
- Local startup
- Observability startup
- Grafana access
- Docker commands
- Kubernetes commands
- Terraform commands
- Architecture
- Design decisions
- Rollback strategy
- Security considerations
- Rough AWS costs
- Future improvements
- AI use
- Alert thresholds

## Documentation Gaps

- Dashboard screenshots are missing.
- AWS plan/apply evidence is missing.
- EC2 deployment evidence is missing.
- AWS rollback evidence is missing.
- README should say no SSH is exposed instead of production-restricted SSH.
- A separate local-image versus registry-image workflow is not always clear.
- Legacy duplicate files may confuse reviewers.

# 9. Complete Architecture

```mermaid
flowchart LR
    Dev[Developer in VS Code] --> Git[Git Commit]
    Git --> GH[GitHub Repository]

    GH --> PR[Pull Request Workflow]
    PR --> Lint[Ruff]
    PR --> Tests[Pytest and Coverage]
    PR --> DockerLint[Hadolint]
    PR --> ShellLint[ShellCheck]
    PR --> ImageTest[Docker Build]
    PR --> Scan[Trivy Critical Scan]

    GH --> Main[Push or Merge to main]
    Main --> Build[GitHub Actions Buildx]
    Build --> Multi[AMD64 and ARM64]
    Multi --> GHCR[GHCR SHA and Semantic Tags]

    GHCR --> OIDC[GitHub OIDC to AWS]
    OIDC --> SSM[AWS Systems Manager]
    SSM --> EC2[EC2 Docker Container]

    App[FastAPI Application] --> AppMetrics[/metrics]
    AppMetrics --> Prometheus

    Host[Host Resources] --> NodeExporter
    NodeExporter --> Prometheus

    Containers[Docker Containers] --> CAdvisor
    CAdvisor --> Prometheus

    App --> JSON[Structured JSON stdout]
    JSON --> Alloy
    Alloy --> Loki

    Prometheus --> Grafana
    Loki --> Grafana

    subgraph Local Kubernetes Path
        Kind[Kind Cluster] --> Deployment
        Deployment --> Pods[2 Application Pods]
        Pods --> Service
        Service --> Ingress
        Deployment --> HPA
    end

    subgraph AWS Infrastructure as Code
        Terraform --> EC2
        Terraform --> SG[Security Group]
        Terraform --> IAM[IAM Role and Instance Profile]
        Terraform --> CW[CloudWatch Logs]
        Terraform --> S3[S3 Remote State]
    end
```

# 10. Application Lifecycle

```text
Code
  ↓
Git commit
  ↓
Pull Request
  ↓
Lint, tests, coverage, Hadolint, ShellCheck, Trivy
  ↓
Merge to main
  ↓
Docker multi-architecture build
  ↓
Registry publication
  ↓
AWS OIDC authentication
  ↓
SSM deployment command
  ↓
EC2 container replacement
  ↓
Health smoke test
  ↓
Success or previous-image rollback
  ↓
Prometheus and Loki monitoring
  ↓
Grafana investigation and alerts
```

# 11. Requirement Status Table

| Assessment requirement | Expected implementation | Current status | Evidence | Remaining work |
|---|---|---|---|---|
| Application | FastAPI service | COMPLETE | `app/main.py` | None |
| `GET /` | Required JSON | COMPLETE | `app/main.py` | None |
| `GET /health` | Health endpoint | COMPLETE | `app/main.py` | None |
| `GET /metrics` | Prometheus metrics | COMPLETE | `app/main.py` | None |
| Metrics | Request/error/latency | COMPLETE | `app/main.py` | None |
| Environment configuration | Environment variables | COMPLETE | `Settings.from_env()` | Add optional validation |
| JSON logs | Structured stdout | COMPLETE | `JsonFormatter` | None |
| SIGTERM shutdown | Graceful shutdown | IMPLEMENTED | `app/__main__.py` | Real SIGTERM test |
| Unit tests | Endpoint tests | COMPLETE | `tests/test_app.py` | None |
| Coverage | 85% threshold | COMPLETE | 98.73% verified | None |
| Multi-stage Dockerfile | Builder/runtime | COMPLETE | `Dockerfile` | None |
| Pinned base | Version pin | COMPLETE | Dockerfile | Optional digest pin |
| Non-root | UID 10001 | COMPLETE | Dockerfile | None |
| Docker healthcheck | Required check | COMPLETE | Dockerfile | None |
| OCI labels | Required metadata | COMPLETE | Dockerfile | None |
| Docker Compose app | Port 8080 | COMPLETE | `docker-compose.yml` | None |
| Restart/resources | Compose settings | COMPLETE | `docker-compose.yml` | None |
| Pull-request checks | Tests/lint/security | IMPLEMENTED | Workflow | Confirm actual run |
| Hadolint | Dockerfile lint | IMPLEMENTED | Workflow | Confirm actual run |
| ShellCheck | Shell lint | IMPLEMENTED | Workflow | Confirm actual run |
| Trivy | Critical gate | IMPLEMENTED | Workflow | Confirm actual run |
| Multiarchitecture build | AMD64/ARM64 | IMPLEMENTED | Deploy workflow | Verify manifest |
| Registry publish | GHCR | IMPLEMENTED | Deploy workflow | Verify package |
| SHA/semanatic tags | Immutable/semantic tags | IMPLEMENTED | Deploy workflow | Verify registry |
| AWS OIDC | Temporary credentials | PARTIAL | Workflow/README | Create IAM role |
| EC2 deployment | SSM deployment | PARTIAL | Workflow/script | AWS runtime |
| EC2 rollback | Previous image restore | IMPLEMENTED | `deploy_ec2.sh` | AWS failure test |
| EC2 infrastructure | EC2/SG/IAM/logs | IMPLEMENTED | Terraform | AWS apply |
| Remote Terraform state | S3 | IMPLEMENTED | Backend config | Create bucket/init |
| State locking | Native lock | IMPLEMENTED | Backend config | Runtime verification |
| Kubernetes Deployment | 2 replicas | COMPLETE | Kind evidence | None |
| Rolling update | Zero-downtime strategy | COMPLETE | Kind evidence | None |
| Readiness/liveness | `/health` | IMPLEMENTED | Deployment | kind already used health |
| Resources | Requests/limits | COMPLETE | Deployment | None |
| Service | ClusterIP | COMPLETE | Service manifest | None |
| Ingress | nginx | IMPLEMENTED | Manifest | Install controller |
| ConfigMap | Configuration | COMPLETE | ConfigMap manifest | None |
| Secret | Runtime secret | IMPLEMENTED | Secret manifest | Deploy real secret only if required |
| Non-root | UID 10001 | COMPLETE | Deployment | None |
| Read-only root | Security context | COMPLETE | Deployment | None |
| HPA | CPU scaling | PARTIAL | HPA manifest | Install Metrics Server |
| Kind cluster | Local Kubernetes | COMPLETE | Verification evidence | None |
| Rollback | `kubectl rollout undo` | COMPLETE | Verification evidence | None |
| Prometheus | Metrics collection | COMPLETE | Runtime targets | None |
| Grafana | Dashboards/datasources | COMPLETE | Runtime API | Screenshots |
| Loki | Structured log storage | IMPLEMENTED | Runtime query | Final ready check |
| Alloy | Docker discovery/parsing | COMPLETE | Runtime Loki result | None |
| Node Exporter | Host metrics | COMPLETE | Runtime target | None |
| cAdvisor | Container metrics | COMPLETE | Runtime target | None |
| Four alerts | Alert rules | COMPLETE | Alert files | Optional notification routing |
| Linux health script | Server collection | COMPLETE | Script | None |
| JSON health output | JSON option | COMPLETE | Script | None |
| Health thresholds | Flags | COMPLETE | Script | None |
| Exit codes | 0/1/2 | COMPLETE | Script | None |
| Log rotation | 10 MB rollover | COMPLETE | Script | Optional retention |
| systemd | Timer | IMPLEMENTED | Unit files | Install on server |
| README | Full instructions | COMPLETE | `README.md` | Fix minor inconsistencies |
| Public repository | GitHub deliverable | COMPLETE | GitHub URL | None |
| AWS deployment | EC2 deployment | MISSING | No AWS evidence | AWS setup and apply |
| AWS rollback | Real rollback | MISSING | No AWS evidence | AWS runtime test |
| Dashboard screenshots | Required evidence | MISSING | No screenshots | Capture/add screenshots |

# 12. Working, Untested, Partial, Missing

## Working Locally

- FastAPI app
- Unit tests
- Docker build and healthcheck
- Docker Compose app
- Full observability stack
- Prometheus scraping
- Loki log queries
- Grafana provisioning
- kind cluster
- Kubernetes rollout/rollback
- Terraform formatting and validation
- Health script
- ShellCheck
- Public repository

## Implemented but Untested

- Pull-request workflow actual execution
- Trivy critical gate
- Hadolint execution
- GHCR publishing
- AMD64/ARM64 manifest
- AWS OIDC role
- EC2 deployment
- EC2 rollback
- Terraform AWS apply
- Remote S3 state
- CloudWatch runtime logging
- Loki `/ready`
- HPA
- nginx ingress
- systemd installation

## Partial

- AWS OIDC/SSM deployment
- Terraform cloud infrastructure
- HPA
- Ingress
- Loki readiness evidence

## Missing

- AWS account resources
- AWS deployment run
- AWS rollback run
- Dashboard screenshots
- Terraform apply evidence
- EC2 public health URL
- AWS destroy evidence

# 13. Technical Risks

## CRITICAL

### AWS deployment cannot run

Evidence:

- Missing AWS credentials
- Missing GitHub AWS variables
- No AWS OIDC role
- No EC2 instance
- No Terraform AWS apply

Impact:

The production EC2 path is not operational.

## HIGH

### EC2 SSM registration is not confirmed

The instance profile grants CloudWatch and ECR permissions but does not clearly grant SSM managed-instance permissions.

Impact:

GitHub Actions may be unable to send a deployment command.

### Private GHCR access is not configured

EC2 deployment scripts call `docker pull` without a registry login.

Impact:

A private GHCR package may fail to pull.

### Terraform backend is external

The S3 bucket is not provisioned by Terraform and no backend initialization evidence exists.

Impact:

Remote state setup may fail or produce inconsistent state.

## MEDIUM

### HPA and Ingress are not runtime-verified

They require Metrics Server and nginx ingress controller.

### Loki `/ready` was not conclusively successful

Loki API queries were responsive, but a previous readiness endpoint returned 503.

### Container memory PromQL formula can have label mismatches

Use explicit label matching where necessary.

### Health script log rotation is basic

It creates one `.1` backup and overwrites it on subsequent rotations.

### README security text is outdated

It mentions restricted SSH, but Terraform has no SSH ingress.

### Duplicate observability files

Root and `observability/` copies can confuse reviewers.

### Docker socket exposure for Alloy

Alloy can read Docker container metadata and logs. It runs as root in the local setup.

Mitigations:

- Keep it internal
- Use a least-privileged host pattern
- Restrict the Docker socket in production

## LOW

- Public HTTP port 8080
- No HTTPS in local setup
- Basic Loki/Prometheus alerting only
- No Alertmanager notification routing
- Measured image size may vary by final layer cache
- Legacy root Python files duplicate `app/`

# 14. Learning Guide

## Docker Concepts

- Dockerfile: build instructions.
- Image: immutable application package.
- Container: running image instance.
- Compose: one-host container orchestration.

Example: Docker builds `devops-task:final`; Compose starts it as `devops-task-app`.

## FastAPI

FastAPI handles HTTP routes and request lifecycle.

Example: `/health` calls the health handler and returns a status object.

## Uvicorn

Uvicorn runs FastAPI and handles SIGTERM shutdown.

## GitHub Actions

Automates PR validation and deployment.

A PR runs checks. A push to `main` builds and deploys.

## Prometheus

Pulls metrics and evaluates alert expressions.

## Grafana

Visualizes metrics and logs and provides dashboards.

## Loki

Stores Docker container logs.

Alloy sends JSON lines to Loki.

## Alloy

Discovers Docker containers and parses logs.

## Node Exporter

Exposes host metrics.

## cAdvisor

Exposes container metrics.

## Terraform

Declaratively manages AWS infrastructure.

Example: it declares EC2, IAM, security group, and CloudWatch resources.

## EC2

Runs Docker and the application in AWS.

## SSM

Deploys and manages EC2 without SSH.

## Kubernetes

Keeps the correct number of Pods running and handles rolling updates.

Example: the Deployment maintains 2 replicas and rolls out 1 new Pod at a time.

## HPA

Measures CPU and adds/removes Pods.

# 15. Next-Step Priorities

## 1. Must Fix Immediately

1. Add AWS SSM permissions to the EC2 IAM instance profile.
2. Create GitHub OIDC trust role.
3. Configure repository AWS variables.
4. Configure GHCR private/public package access.
5. Correct README SSH documentation.

## 2. Assessment Compliance

1. Create S3 state bucket.
2. Configure backend HCL.
3. Run Terraform plan.
4. Apply Terraform.
5. Verify EC2 `/health`.
6. Verify CloudWatch log delivery.
7. Capture dashboard screenshots.

## 3. Execution Verification

1. Run the Pull Request workflow.
2. Verify GHCR multiarch package.
3. Test AWS OIDC.
4. Test SSM deployment.
5. Test deployment rollback.
6. Verify HPA.
7. Verify Ingress.
8. Finalize Loki readiness.

## 4. Documentation Evidence

Add:

- Terraform plan output
- EC2 public URL
- EC2 health response
- GitHub Actions deployment run
- SSM command logs
- CloudWatch logs
- rollback output
- three dashboard screenshots
- Terraform destroy evidence

## 5. Optional Improvements

- Alertmanager notification routing
- Image signing
- SBOM generation
- OpenTelemetry tracing
- Kubernetes Helm chart
- Custom VPC
- HTTPS/load balancer
- External Secrets
- Ansible host hardening

# 16. Final Technical Conclusion

The project is strong in application, container, local observability, kind Kubernetes, shell automation, Terraform syntax, and documentation.

The remaining submission blockers are mostly account-dependent:

- AWS account setup
- AWS OIDC role
- S3 remote state
- EC2 deployment
- EC2 rollback evidence
- Dashboard screenshots
- AWS destruction evidence

It is not advisable to mark the AWS or screenshot sections as complete until real evidence exists.
