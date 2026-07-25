# IAM Review Checklist (AWS / GCP)

Source references:
- AWS IAM security best practices: https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html
- AWS: identifying unintended resource access with policy analysis / privilege escalation writeups
  (e.g., "Understanding AWS privilege escalation" — Rhino Security Labs class of techniques):
  https://rhinosecuritylabs.com/aws/aws-privilege-escalation-methods-mitigation/
- Google Cloud IAM best practices: https://cloud.google.com/iam/docs/using-iam-securely
- Google Cloud predefined vs. basic roles: https://cloud.google.com/iam/docs/understanding-roles
- Google Cloud IAM Conditions: https://cloud.google.com/iam/docs/conditions-overview
- Google Cloud Organization Policy Service: https://cloud.google.com/resource-manager/docs/organization-policy/overview

Use this checklist during the review's "Findings" pass. Every flagged item needs a statement
index, binding, ARN/resource name, or diff line as evidence.

## AWS IAM

### Privilege Escalation Patterns to Check

- [ ] `iam:PassRole` combined with a service that can execute code as that role
      (`ec2:RunInstances`, `lambda:CreateFunction` + `lambda:InvokeFunction`,
      `ecs:RunTask`, `glue:CreateDevEndpoint`, `datapipeline:CreatePipeline`).
- [ ] `iam:CreatePolicyVersion` / `iam:SetDefaultPolicyVersion` on a policy the principal can
      already reach — allows self-granting new permissions on an existing policy.
- [ ] `iam:AttachUserPolicy` / `iam:AttachRolePolicy` / `iam:AttachGroupPolicy` combined with
      access to an administrative managed policy.
- [ ] `iam:CreateAccessKey` for another user — allows impersonating a more privileged user.
- [ ] `iam:UpdateAssumeRolePolicy` — allows a principal to grant itself (or another principal)
      the ability to assume a role it does not currently trust.
- [ ] `sts:AssumeRole` reachable on a role with a broader permission set than the requesting
      principal, without a compensating `Condition` (e.g., MFA, source IP, ExternalId).
- [ ] `lambda:UpdateFunctionCode` on a function whose execution role is more privileged than the
      caller — allows privilege escalation by editing code that runs with the more privileged role.
- [ ] `cloudformation:CreateStack` with the ability to pass an administrative role.

### Wildcards

- [ ] `"Action": "*"` or `"Action": "service:*"` where only a narrow set of actions is needed.
- [ ] `"Resource": "*"` where the action is a mutating/sensitive one (write, delete, put-policy).
- [ ] `"Principal": "*"` in a resource-based policy (bucket policy, KMS key policy, Lambda
      resource policy) without a compensating `Condition` — effectively public.
- [ ] Resource ARN patterns with a wildcard in the account/role-name segment
      (`arn:aws:iam::*:role/*`), which can match roles/accounts not intended.

### Cross-Account Trust

- [ ] `AssumeRolePolicyDocument` `Principal` referencing an AWS account ID not on the known
      partner-account list.
- [ ] Trust policy missing `sts:ExternalId` for a third-party cross-account role (confused
      deputy risk).
- [ ] Trust policy `Principal` set to `"*"` or an overly broad service principal.
- [ ] Resource policies (S3 bucket policy, KMS key policy) granting access to `Principal`
      values outside the account/org.

### Conditions

- [ ] `aws:SourceIp` restriction removed from a previously IP-restricted policy.
- [ ] `aws:MultiFactorAuthPresent: true` removed from a sensitive action's condition.
- [ ] `aws:PrincipalOrgID` removed, widening a resource policy beyond the organization.
- [ ] `aws:SecureTransport: true` removed, allowing non-TLS access.
- [ ] `sts:ExternalId` removed or made optional on a cross-account trust relationship.

## GCP IAM

### Privilege Escalation Patterns to Check

- [ ] `iam.serviceAccounts.actAs` (or the `Service Account User`/`Token Creator` roles) combined
      with a way to trigger the service account's code (Cloud Functions, Cloud Run, Compute
      Engine instance with that SA attached, Cloud Build).
- [ ] `iam.serviceAccountKeys.create` — allows minting a long-lived key for a service account the
      principal can reach.
- [ ] `iam.roles.update` on a custom role the principal's own binding depends on — allows
      self-widening a custom role definition.
- [ ] `resourcemanager.projects.setIamPolicy` — allows the principal to grant itself any role on
      the project.
- [ ] `deploymentmanager.deployments.create` / Cloud Build triggers with a highly privileged
      default service account attached, reachable by a lower-privileged principal.
- [ ] `orgpolicy.policy.set` — allows relaxing Organization Policy constraints that otherwise
      constrain privilege (e.g., domain restricted sharing, service account key creation).

### Wildcards / Basic Roles

- [ ] Binding uses a basic/primitive role (`roles/owner`, `roles/editor`, legacy
      `roles/viewer` at project scope) instead of a predefined or custom least-privilege role.
- [ ] Binding member is `allUsers` or `allAuthenticatedUsers` on a non-public-by-design resource.
- [ ] Custom role definition includes a broad permission set (e.g., `*.setIamPolicy`,
      `resourcemanager.*`) beyond what the stated purpose requires.

### Cross-Project / Cross-Organization Trust

- [ ] IAM binding grants a member from an external Google Cloud organization or a personal
      Gmail-style identity where only workspace/domain identities are expected.
- [ ] Workload Identity Federation pool/provider trust configuration widened (attribute
      condition removed or loosened, allowing more external identities to impersonate the
      service account).
- [ ] Shared VPC / cross-project service account bindings added without a documented need.

### Conditions / Organization Policy

- [ ] IAM Condition (e.g., `resource.name.startsWith(...)`, `request.time < timestamp(...)`)
      removed or loosened on an existing binding.
- [ ] Organization Policy constraint relaxed: `iam.disableServiceAccountKeyCreation`,
      `iam.allowedPolicyMemberDomains`, `compute.vmExternalIpAccess`,
      `constraints/iam.automaticIamGrantsForDefaultServiceAccounts`.
- [ ] Deny policy binding removed or scoped down where it previously blocked a sensitive action.

## Cross-Provider Review Discipline

- Always compare granted permissions to the stated purpose of the change (PR description,
  ticket) and flag the gap, even when no named escalation technique applies.
- When a change is part of a Terraform plan, cross-reference with `terraform-plan-review` for
  the resource address so both reviews point at the same diff location.
- Findings that identify a live (already-applied) escalation path are a security finding, not
  just a change-review comment — hand off to the `ciso` skill's threat-model workflow for
  independent validation rather than resolving severity unilaterally.
