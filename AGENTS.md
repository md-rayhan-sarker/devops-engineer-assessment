<!-- BEGIN AWS Agent Toolkit rules -->
# AWS Guidance

- Where these AWS rules conflict with the project's own instructions, the project's instructions take precedence.
- Prefer the AWS MCP Server for AWS interactions. It provides sandboxed execution, observability, and audit logging. If unavailable, use the AWS CLI directly.
- For any AWS task or AWS question, first search AWS documentation with `agent_skills` and load the matching skill before relying on general knowledge.
- When uncertain about specific AWS API parameters, permissions, limits, or error codes, verify against AWS documentation and state uncertainty if confirmation is unavailable.
- Before reporting that AWS resources or records do not exist, read all relevant results and search all required Regions and scopes where they could exist. If not all can be checked, clearly identify the search as partial.
- Use the runtime deployment, invoked alias or version, and active template as evidence of current AWS behavior. A stored draft or newer un-deployed template is not proof of live behavior.
- Confirm causes only when configuration, logs, or runtime data supports them. Label remaining explanations as unverified and identify what must be checked.
- Read complete error records and full fields before interpreting failed executions or AWS logs.
- Do not guess when an AWS field is missing, null, empty, or undefined. Find the input or query that supplied the value before interpreting it.
- When creating infrastructure, prefer infrastructure as code with AWS CDK or CloudFormation. Follow AWS Well-Architected Framework principles.
- Do not use em dashes in AWS resource names or descriptions. Use hyphens instead.
- Secret Safety: load the `aws-secrets-manager` skill first for any secret, credential, API key, token, or password task. Do not expose secret values to context or call Secrets Manager retrieval APIs directly. Use `{{resolve:secretsmanager:secret-id:SecretString:json-key}}` with `asm-exec` at runtime.

## Before You Conclude

- Look in all likely AWS locations before deciding requested resources or records cannot exist.
- Treat authentication and AccessDenied errors as blockers and report exactly what they prevent.
- Retry throttling with backoff. Do not retry authentication errors by changing Regions.
<!-- END AWS Agent Toolkit rules -->
