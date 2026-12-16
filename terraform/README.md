# Infrastructure as Code (Terraform)

This directory contains the Terraform configuration used to provision and manage the Google Cloud Platform (GCP) infrastructure for the **IMGW Data Platform**.

## Provisioned Resources

Running this configuration creates the following GCP resources:
* **Project APIs:** Enables required Google Cloud services (`storage`, `bigquery`, `run`, `workflows`, `cloudscheduler`, `artifactregistry`, `iam`, `serviceusage`).
* **Google Cloud Storage (GCS):** A Data Lake bucket for raw NDJSON files ingested from the IMGW API, configured with a lifecycle policy to transition older files to a cheaper storage class (`NEARLINE` by default).
* **BigQuery Datasets:** Three datasets representing the Medallion architecture layers: `raw`, `staging`, and `marts`.
* **Artifact Registry:** A private Docker repository (`imgw-repo`) to store container images for the ingestion and `dbt` jobs.
* **Cloud Run Jobs:** Jobs for IMGW ingestion, standalone GIOS air-quality ingestion, and `dbt` transformations.
* **IAM & Service Account:** A dedicated service account (`imgw-pipeline-sa`) with permissions to read/write GCS objects, execute BigQuery jobs, and invoke Cloud Run/Workflows.

## Prerequisites

Before deploying the infrastructure, ensure you have the following:
1. **A Google Cloud Project** created manually in the [GCP Console](https://google.com) with an active **Billing Account** linked.
2. **CLI Tools installed locally:**
   * [Terraform](https://hashicorp.com) (`>= 1.5.0`)
   * [Google Cloud CLI (`gcloud`)](https://google.com)
   * `make` (optional, for shortcut commands from the root directory)

## Setup & Deployment

### 1. Authenticate with Google Cloud
Log in to your Google account and configure Application Default Credentials (ADC) so Terraform can authenticate securely without downloading JSON key files:

```bash
gcloud auth login
gcloud config set project YOUR_PROJECT_ID
gcloud auth application-default login
```

### 2. Configure Variables
Copy the example variables file and fill in your project details:

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
```

Edit `terraform/terraform.tfvars` with your values:

```hcl
project_id  = "your-gcp-project-id"
region      = "us-east1" # or "europe-central2"
bucket_name = "your-globally-unique-bucket-name"
```

### 3. Deploy Infrastructure
From the **root directory** of the repository, run:

```bash
make tf-init   # Initialize Terraform and download the Google provider
make tf-plan   # Preview the infrastructure changes
make tf-apply  # Provision the resources in GCP
```

*(Alternatively, you can run `terraform init`, `terraform plan`, and `terraform apply` directly inside the `terraform/` directory).*

### Run the ingestion workflow

The scheduled workflow runs the IMGW and GIOS ingestion jobs in parallel, then runs dbt after both ingestion jobs succeed. To trigger the full workflow manually from the repository root:

```bash
make run-workflow
```

To run only the GIOS ingestion job manually, use `make run-gios`. It writes timestamped NDJSON files under `air_quality_gios/` in the raw GCS bucket and appends the measurements to `raw.air_quality_gios` in BigQuery.

## Cleanup

To tear down all provisioned resources and avoid ongoing cloud costs, run from the root directory:

```bash
make tf-destroy
```

