# DevOps Engineer Assessment — Md Rayhan Sarker

Repository: <https://github.com/md-rayhan-sarker/devops-engineer-assessment>

This repository implements the DevOps assessment's application, container, CI/CD, AWS, Kubernetes, observability, automation, and documentation requirements for Md Rayhan Sarker.

## Quick Start

Prerequisites: Docker Desktop/Engine + Compose v2, Python 3.12, Terraform >=1.6, kubectl, and an optional local Kubernetes cluster.

```bash
python -m venv .venv
. .venv/bin/activate        # Windows: .venv\Scripts\Activate.ps1
pip install -r requirements-dev.txt
pytest
ruff check .

make up
curl http://localhost:8080/health
curl http://localhost:8080/metrics
```

## Observability

Start all local services:

```bash
cp .env.example .env
# Edit .env and replace GRAFANA_ADMIN_PASSWORD with a strong local password.
docker compose --env-file .env -f docker-compose.yml -f docker-compose.monitoring.yml up --build -d
```

Open Grafana at <http://localhost:3000> with the `admin` user and the password supplied through `GRAFANA_ADMIN_PASSWORD`.

| Service | Host access | Internal endpoint |
|---|---|---|
| App | http://localhost:8080 | app:8080 |
| Grafana | http://localhost:3000 | grafana:3000 |
| Prometheus | Internal only | prometheus:9090 |
| Loki | Internal only | loki:3100 |
| Alloy | Internal only | alloy:12345 |
| Node Exporter | Internal only | node-exporter:9100 |
| cAdvisor | Internal only | cadvisor:8080 |

Three dashboards are provisioned from `dashboards.yml`: Application, Host, and Containers. Prometheus and Loki are provisioned from `datasources.yml`.

Mandatory components:

- **Prometheus** scrapes the app, Node Exporter, and cAdvisor. Data is retained for 15 days and capped at 2 GB.
- **Grafana** is the only monitoring service published to the host on loopback port 3000.
- **Loki** receives structured logs and retains them for 7 days.
- **Grafana Alloy** discovers Compose containers through `/var/run/docker.sock` and forwards app JSON logs to Loki.
- **Node Exporter** provides host CPU, memory, disk, and network metrics.
- **cAdvisor** provides per-container CPU and memory metrics.

Labels intentionally include only low-cardinality fields (`level`, `service`, `container`). Request `path`, `method`, `status`, and `duration_ms` are parsed by Alloy and stored as structured metadata for filtering, avoiding high-cardinality indexed labels.

### Investigating an application error spike
1. Open the Application dashboard and select a short time range around the spike.
2. Relate the increase in `http_request_errors_total` to latency and request-rate panels.
3. Use the dashboard's Loki panel with `{service="app"}` and filter `level="error"` or structured metadata `path="/"` to find exception records.
4. Correlate timestamps with container restarts, host saturation, and memory-limit pressure in Host/Containers dashboards.

## Docker

```bash
docker build --build-arg VERSION=1.0.0 --build-arg GIT_SHA=$(git rev-parse HEAD) -t devops-task:1.0.0 .
docker run --rm -p 8080:8080 devops-task:1.0.0
```

The Dockerfile uses Alpine pinned to `python:3.12.8-alpine3.21`, builds wheels in a separate stage, drops to UID/GID 10001, and uses an exec-form entrypoint for graceful SIGTERM handling.

Local verification image size: **97.6 MB** (`97624830` bytes).

## Kubernetes

```bash
docker build -t devops-task:local .
kind create cluster --name rayhan-assessment
kind load docker-image devops-task:local --name rayhan-assessment
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/configmap.yaml
# Create the Secret locally as described below, rather than committing a value.
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/hpa.yaml
kubectl apply -f k8s/ingress.yaml

# Metrics Server is required for CPU-based HPA.
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
kubectl -n kube-system patch deployment metrics-server --type='json' -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'

kubectl -n devops-task rollout status deployment/devops-task
kubectl -n devops-task port-forward service/devops-task 8081:80
curl http://localhost:8081/health
```

For Ingress locally, install the nginx ingress controller and map `devops-task.local` to the cluster IP.

Zero-downtime update and rollback:

```bash
kubectl -n devops-task set image deployment/devops-task app=devops-task:local-v2
kubectl -n devops-task rollout status deployment/devops-task
kubectl -n devops-task rollout undo deployment/devops-task
kubectl -n devops-task rollout status deployment/devops-task
kubectl -n devops-task rollout history deployment/devops-task
```

Capture the status/history output in your evidence. Never commit a real Kubernetes Secret. Create it at deployment time (`kubectl create secret` or an external-secrets controller); `k8s/secret.yaml` contains only a replace-me placeholder.

For EKS, use an AWS Load Balancer Ingress Controller or NGINX, External Secrets or AWS Secrets Manager, IAM Roles for Service Accounts, the metrics server for HPA, and managed node groups or Karpenter.

## Terraform

Create and configure the remote-state bucket, copy `terraform/backend.hcl.example` to `terraform/backend.hcl`, and set a unique bucket name. `backend.hcl` is a local secret/configuration file and must not be committed.

```bash
aws s3api create-bucket --bucket rayhan-devops-assessment-tfstate --region eu-north-1 --create-bucket-configuration LocationConstraint=eu-north-1
terraform -chdir=terraform init -backend-config=backend.hcl
terraform -chdir=terraform plan -out=rayhan.plan -var='environment=staging' -var='container_image=ghcr.io/md-rayhan-sarker/devops-engineer-assessment:1.0.0'
terraform -chdir=terraform apply rayhan.plan
terraform -chdir=terraform destroy -var='environment=staging' -var='container_image=ghcr.io/md-rayhan-sarker/devops-engineer-assessment:1.0.0'
```

The EC2 role permits only CloudWatch log writes and public/GHCR image pulls. EC2 management is performed through AWS SSM, so the security group exposes only port 8080 and has no SSH ingress. The instance requires IMDSv2.

## Linux Health Script

```bash
chmod 0755 scripts/system_health.sh
./scripts/system_health.sh --help
./scripts/system_health.sh --disk 80 --cpu 90 --mem 85
./scripts/system_health.sh --json --log /tmp/health_log.txt
```

Exit codes: `0` healthy, `1` warning, `2` critical/invalid arguments. The script rotates the log above 10 MiB. Install `systemd/system-health.service` and `.timer`, with the script at `/usr/local/bin/system_health.sh`, using `systemctl enable --now system-health.timer`.

## CI/CD

Pull requests run Ruff, pytest/coverage, Hadolint, ShellCheck, image build, and Trivy; CRITICAL vulnerabilities fail the job. Main builds amd64/arm64, pushes immutable SHA and semantic tags to GHCR, and deploys by AWS OIDC/SSM. Required GitHub variable: `AWS_DEPLOY_ROLE_ARN`, `AWS_REGION`, `EC2_INSTANCE_ID`. `GITHUB_TOKEN` supplies GHCR package permissions; no access key is needed.

### GitHub Repository Setup

1. Enable Actions in repository Settings.
2. Add repository variables:
   - `AWS_REGION`: deployment region, for example `eu-north-1`
   - `AWS_DEPLOY_ROLE_ARN`: ARN of the OIDC role trusted by GitHub Actions
   - `EC2_INSTANCE_ID`: EC2 instance managed by SSM
3. Configure an OIDC trust for `repo:md-rayhan-sarker/devops-engineer-assessment:ref:refs/heads/main`.
4. Grant the role only `ssm:SendCommand`, `ssm:GetCommandInvocation`, and `ssm:ListCommandInvocations` for the target instance.
5. GHCR package publishing uses `GITHUB_TOKEN`; no AWS access key is stored in GitHub.

## Architecture

```mermaid
flowchart LR
  Dev[Developer commit] --> PR[PR: lint, tests, coverage, Hadolint, ShellCheck, Trivy]
  PR --> Main[Merge to main]
  Main --> CI[GitHub Actions: buildx amd64/arm64]
  CI --> GHCR[GHCR immutable tags]
  GHCR --> OIDC[AWS OIDC role]
  OIDC --> SSM[SSM Run Command]
  SSM --> EC2[EC2 Docker app]

  App[App /metrics + JSON logs] --> Prom[Prometheus]
  Node[Node Exporter] --> Prom
  CAdv[cAdvisor] --> Prom
  Containers[Docker containers] --> Alloy[Grafana Alloy]
  Alloy --> Loki[Loki]
  Prom --> Grafana[Grafana]
  Loki --> Grafana

  subgraph Kubernetes
    Deploy[Deployment 2 replicas] --> Svc[Service]
    Svc --> Ing[Ingress]
    HPA[CPU HPA] --> Deploy
  end
```

## Design Decisions

- Alpine is a practical small production image and is explicitly pinned; distroless would require a stronger build/runtime verification path.
- EC2 is appropriate for this small single-host deployment. ECS reduces host operations, while EKS is more suitable for multi-service orchestration at higher cost.
- Release tags are immutable commit SHAs and semver values; `latest` is never used for deployment.
- JSON logs keep fields structured, while low-cardinality labels avoid Loki cost and cardinality issues.

## Deployment and Rollback

After merge, the immutable image is built, tested, and pushed. GitHub Actions assumes an AWS role over OIDC and uses SSM to deploy. Health is checked for a bounded window. Any failure restores the previously running image tag and returns failure. Kubernetes similarly uses zero-downtime RollingUpdate and `kubectl rollout undo`.

## Security Considerations

- No static AWS keys; OIDC and instance-profile credentials are used.
- The image runs UID 10001, drops privileges, is read-only, and is vulnerability scanned.
- The EC2 security group exposes only application port 8080. SSH is not opened; EC2 management is performed through AWS SSM.
- Grafana credentials come from `GRAFANA_ADMIN_PASSWORD`; Kubernetes/EC2 secrets use Kubernetes Secrets, AWS Secrets Manager, or environment secrets rather than source control.
- Internal monitoring services are on a private Compose network.

## Rough Monthly AWS Cost

A test/staging `t3.micro` in a default VPC is roughly `$8-10` compute, `$3-5` 20 GiB gp3 storage, CloudWatch Logs `$0.50-2` for modest retention, and `$1-5` data transfer. Allow `$15-25/month`; production redundancy or NAT/EKS would cost materially more.

## What I Would Improve

- Add an integration smoke test, automated Terraform policy checks, Kubernetes policy checks, artifact signing/SBOM, Alertmanager routing, and an E2E staging environment.
- Replace placeholder image registry values with the final GHCR/ECR URL and add real deployment evidence.

## AI Use Note

AI tools were used for scaffolding and code review. Every generated CI, Terraform, Kubernetes, application, and automation part should be reviewed and tested against the target account/cluster before production use.

## Alerting Rationale

| Alert | Threshold | `for` duration | Reason |
|---|---:|---:|---|
| App instance down | `up == 0` | 1 minute | Allows one transient scrape failure while detecting an unavailable instance promptly. |
| Application high error rate | `> 5%` 5xx responses | 5 minutes | A five-minute window avoids alert noise while exceeding 5% indicates a sustained user-impacting regression. |
| Application p95 latency | `> 500 ms` | 10 minutes | 500 ms is a conservative local/SIM-sized SLO; 10 minutes prevents brief load spikes from paging. |
| Host disk usage | `> 80%` | 15 minutes | Leaves 20% free for logs and container growth; the longer duration allows normal temporary usage. |
| Host CPU usage | `> 90%` | 15 minutes | Sustained saturation can cause latency and scheduling loss before 15 minutes. |
| Container memory near limit | `> 90%` | 5 minutes | A 90% working-set threshold provides an early OOM-kill warning. |

These rules are provisioned in `observability/prometheus/rules/alerts.yml`.

## Visual Verification Evidence

The following evidence was reviewed during local and AWS setup verification:

### Grafana dashboards

- **Host dashboard:** host CPU, memory, disk, network, and Node Exporter data panels.
- **Application dashboard:** request rate, error rate, latency panels, and application Loki logs.
- **Containers dashboard:** container CPU, memory, and container log views.

To preserve the images in the repository, save the screenshots as:

```text
docs/screenshots/host-dashboard.png
docs/screenshots/application-dashboard.png
docs/screenshots/containers-dashboard.png
docs/screenshots/github-oidc-role.png
docs/screenshots/aws-account-status.png
```

Then add them with:

```markdown
![Host dashboard](docs/screenshots/host-dashboard.png)
![Application dashboard](docs/screenshots/application-dashboard.png)
![Containers dashboard](docs/screenshots/containers-dashboard.png)
![GitHub OIDC role](docs/screenshots/github-oidc-role.png)
```

The screenshot files themselves were not available in the workspace or Git repository, so the README intentionally does not reference nonexistent image assets.

## AWS Deployment Status

AWS deployment could not be completed in this submission environment because the GitHub OIDC/AWS credential path and project service activation were not ready. The repository does contain the AWS role trust policy, GitHub Actions deployment workflow, EC2 Terraform configuration, SSM deployment script, and rollback logic.

This is not an application or Docker failure. Local Docker, monitoring, unit tests, Terraform validation, and Kubernetes rollout/rollback were verified independently.

The AWS role created for GitHub Actions is documented in IAM as `github-actions-deploy-role`. Before deployment can proceed, the repository variables and AWS project prerequisites must be active:

- `AWS_DEPLOY_ROLE_ARN`
- `AWS_REGION=eu-north-1`
- `EC2_INSTANCE_ID`
- EC2, S3, Systems Manager, and CloudWatch Logs available in the project
- EC2 instance profile with the required SSM and CloudWatch permissions
