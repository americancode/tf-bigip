# tf-bigip

OpenTofu configuration and GitLab CI/CD pipeline for BIG-IP with first-class multi-cluster support.

## Cluster model

Declare each cluster in its own YAML file under `config/clusters/`. Each cluster has:

- one control-plane VIP address
- two or more worker-facing ingress VIPs
- optional GTM server registration metadata

The intended shape for your use case is:

- `cluster-a`
- `cluster-b`
- `cluster-c`
- `cluster-d`

Declare GTM application entries in `config/gtm-applications.yaml`. Each application can point at two or more cluster ingress VIPs.

## What gets created per cluster

Frontend VIP roles:

- one control-plane VIP
- one ingress VIP such as `ingress-external`
- one ingress VIP such as `ingress-internal`

LTM objects:

- control-plane pool for `6443`
- control-plane pool for `9543`
- two control-plane virtual servers on the same control-plane VIP
- one pool and one virtual server for each worker-facing ingress VIP

Important:
If the control-plane frontend must serve both `6443` and `9543`, BIG-IP normally needs two LTM virtual server objects on that single VIP address. So the configuration models three frontend VIP roles per cluster, but the control plane becomes two listeners under the hood.

## Files

- `providers.tf`: OpenTofu version and BIG-IP provider
- `backend.tf`: S3-compatible backend definition
- `config.tf`: loads committed cluster and GTM application YAML files
- `ltm.tf`: nodes, pools, pool attachments, and virtual servers for all clusters
- `gtm.tf`: GTM server registration plus application wide IPs spanning clusters
- `.gitlab-ci.yml`: validate, plan, and manual apply pipeline

## Required GitLab CI/CD variables

Set these as protected or masked variables in GitLab:

- `AWS_ACCESS_KEY_ID`
- `AWS_SECRET_ACCESS_KEY`
- `TF_STATE_BUCKET`
- `TF_STATE_KEY`
- `TF_STATE_REGION`
- `TF_STATE_ENDPOINT` if you are using non-AWS object storage
- `TF_VAR_bigip_password`

Optional CI variables for generic S3 endpoints:

- `TF_STATE_FORCE_PATH_STYLE`
- `TF_STATE_SKIP_REGION_VALIDATION`
- `TF_STATE_SKIP_CREDENTIALS_VALIDATION`
- `TF_STATE_SKIP_REQUESTING_ACCOUNT_ID`

All non-secret OpenTofu input data can live in committed files. This repo defaults CI to `vars/prod.tfvars` plus the YAML files in `config/`.

## Local usage

```bash
cp backend.hcl.example backend.hcl
export TF_VAR_bigip_password='your-secret'
tofu init -backend-config=backend.hcl
tofu plan -var-file=vars/prod.tfvars
tofu apply -var-file=vars/prod.tfvars
```

If you want to skip remote state locally:

```bash
tofu init -backend=false
```

## Example cluster layout

Each cluster can define:

- `control_plane.vip_address`
- `control_plane.nodes`
- `ingress_vips.ingress-external`
- `ingress_vips.ingress-internal`
- `gtm_server.server_name`

That lets you keep one reusable project for cluster A through D without copy-pasting modules or directories.

## Committed Config Files

The pipeline expects committed files:

- `vars/prod.tfvars`
- `config/clusters/cluster-a.yaml`
- `config/clusters/cluster-b.yaml`
- `config/clusters/cluster-c.yaml`
- `config/clusters/cluster-d.yaml`
- `config/gtm-applications.yaml`

You can add more and switch between them with the GitLab variable:

- `TF_VARS_FILE`

Example:

- `vars/dev.tfvars`
- `vars/stage.tfvars`
- `vars/prod.tfvars`

With that pattern, the only OpenTofu secret that needs to stay in GitLab CI/CD variables is:

- `TF_VAR_bigip_password`

## GTM application layout

Each GTM application can define:

- `fqdn`
- `pool_name`
- `members[0].cluster_name`
- `members[0].vip_name`
- `members[1].cluster_name`
- `members[1].vip_name`

This supports patterns such as:

- `my-application-a.some.domain.com`
- `my-application-b.some.domain.com`
- `my-application-c.some.domain.com`
- `my-application-d.some.domain.com`

where each wide IP typically balances across two different Kubernetes clusters.

## GTM / GLB note

The LTM portion is native provider-managed.

The GTM portion still uses `bigip_command` because the F5 provider does not expose GTM resources the same way it exposes LTM resources. It is functional, but it is command-backed rather than fully declarative.
