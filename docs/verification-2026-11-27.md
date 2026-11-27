# Rayhan — Verification Evidence

Date: 2026-11-27

## Application

- Docker Compose application container: `devops-task-app`
- Status: running and healthy
- Health endpoint: `{"status":"ok"}` at `http://localhost:8080/health`
- Required metrics exposed:
  - `http_requests_total`
  - `http_request_errors_total`
  - `http_request_duration_seconds`

## Container Build

- Final image built successfully as `devops-task:final`
- Final image size: `97624830` bytes
- Temporary runtime smoke test returned `{"status":"ok"}` from `/health`
- Temporary container was removed after validation

## Unit Tests

- Result: 8 tests passed
- Application coverage: 98.73%
- Ruff: all checks passed
- Health and EC2 deployment scripts: ShellCheck passed

## Docker Compose Observability

All seven Compose services were started successfully:

- `devops-task-app`
- `devops-task-prometheus-1`
- `devops-task-loki-1`
- `devops-task-alloy-1`
- `devops-task-grafana-1`
- `devops-task-cadvisor-1`
- `devops-task-node-exporter-1`

Grafana health: database `ok`, version `11.4.0`.

Provisioned Grafana dashboards:

- Application
- Containers
- Host

Prometheus API target health:

- `app:8080`: `up`
- `cadvisor:8080`: `up`
- `node-exporter:9100`: `up`

## Alerting

Prometheus rules include application down/error/latency alerts plus host disk/CPU and container memory alerts. Threshold and duration rationale is documented in `README.md`.

## Terraform Status

- Terraform binary: installed as `v1.17.2`
- AWS provider `hashicorp/aws v5.100.0` initialized successfully
- `.terraform.lock.hcl` was created
- `terraform fmt -check -diff` passed
- `terraform validate` reports: `Success! The configuration is valid.`
- AWS `plan/apply` requires account credentials and a real state backend

## Kubernetes Status

- kind installed as `v0.33.0`
- Local cluster: `rayhan-assessment`
- `kubectl` applied the namespace and remaining manifests
- Deployment: 2/2 replicas available and ready
- Pods: 2 running Pods
- Rollout update: `devops-task:local-v2` updated successfully without reducing availability
- Rollout history revisions: revision 1 and revision 2 observed
- `kubectl rollout undo` completed successfully
- Final rollback image: `devops-task:local`
- Post-rollback Pods: 2 running Pods
- The HPA manifest is deployed; CPU metrics are `unknown` until Metrics Server is installed
- The Ingress manifest is deployed; nginx ingress remains cluster-controller dependent

## Remaining External Evidence

AWS credentials and an AWS account are required for Terraform plan/apply and EC2/SSM deployment. GitHub Actions logs or screenshots should be captured after a real deployment. Destroy all AWS resources afterward.
