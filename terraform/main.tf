# 1. Enable google apis
resource "google_project_service" "apis" {
  for_each = toset([
    "serviceusage",
    "iam",
    "storage",
    "bigquery",
    "artifactregistry",
    "run",
    "workflows",
    "cloudscheduler"
  ])

  service            = "${each.key}.googleapis.com"
  disable_on_destroy = false
}

# 2. Bucket GCS for raw JSON data (Data Lake)
resource "google_storage_bucket" "raw_data_bucket" {
  name                        = var.bucket_name
  location                    = var.region
  storage_class               = var.default_storage_class
  force_destroy               = true
  uniform_bucket_level_access = true

  # Change storage class for files older than 180 days
  lifecycle_rule {
    condition {
      age = var.archive_after_days
    }
    action {
      type          = "SetStorageClass"
      storage_class = var.archive_storage_class
    }
  }

  depends_on = [google_project_service.apis]
}

# 3. BigQuery Datasets (raw, staging and marts layers)
resource "google_bigquery_dataset" "datasets" {
  for_each                   = toset(["raw", "staging", "marts"])
  dataset_id                 = each.key
  location                   = var.region
  delete_contents_on_destroy = true

  depends_on = [google_project_service.apis]
}

# 4. Repository in Artifact Registry Docker images (Python and dbt)
resource "google_artifact_registry_repository" "docker_repo" {
  location      = var.region
  repository_id = "imgw-repo"
  description   = "Docker images for project IMGW Data Platform"
  format        = "DOCKER"

  depends_on = [google_project_service.apis]
}

# 5. Service Account for Cloud Run and Workflows tasks
resource "google_service_account" "pipeline_sa" {
  account_id   = "imgw-pipeline-sa"
  display_name = "Service Account for IMGW pipeline"

  depends_on = [google_project_service.apis]
}

# 6. Perimissions for service account
resource "google_project_iam_member" "sa_roles" {
  for_each = toset([
    "roles/storage.objectAdmin", # write to gcs 
    "roles/bigquery.dataEditor", # BigQuery roles
    "roles/bigquery.jobUser",
    "roles/run.invoker", # running Cloud Run
    "roles/run.developer",
    "roles/workflows.invoker"
  ])

  project = var.project_id
  role    = each.key
  member  = "serviceAccount:${google_service_account.pipeline_sa.email}"
}
