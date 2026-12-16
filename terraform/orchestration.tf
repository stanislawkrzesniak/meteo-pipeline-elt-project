resource "google_cloud_run_v2_job" "ingest_job" {
  name     = "imgw-ingest-job"
  location = var.region

  template {
    template {
      service_account = google_service_account.pipeline_sa.email
      max_retries     = 1
      timeout         = "300s"

      containers {
        image   = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.docker_repo.repository_id}/ingestion:latest"
        command = ["/app/.venv/bin/python"]
        args    = ["-m", "src.main"]

        env {
          name  = "GCP_PROJECT_ID"
          value = var.project_id
        }
        env {
          name  = "GCS_BUCKET_NAME"
          value = google_storage_bucket.raw_data_bucket.name
        }
        env {
          name  = "BQ_DATASET"
          value = "raw"
        }
        env {
          name  = "BQ_TABLE"
          value = "imgw_synop"
        }
      }
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_cloud_run_v2_job" "gios_air_quality_ingest_job" {
  name     = "gios-air-quality-ingest-job"
  location = var.region

  template {
    template {
      service_account = google_service_account.pipeline_sa.email
      max_retries     = 1
      timeout         = "3600s"

      containers {
        image   = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.docker_repo.repository_id}/ingestion:gios-sensor-data-400-20261216"
        command = ["/app/.venv/bin/python"]
        args    = ["-m", "src.ingest_air_quality_gios"]

        env {
          name  = "GCP_PROJECT_ID"
          value = var.project_id
        }
        env {
          name  = "GCS_BUCKET_NAME"
          value = google_storage_bucket.raw_data_bucket.name
        }
        env {
          name  = "BQ_DATASET"
          value = "raw"
        }
        env {
          name  = "BQ_TABLE_GIOS"
          value = "air_quality_gios"
        }
      }
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_cloud_run_v2_job" "dbt_job" {
  name     = "dbt-transform-job"
  location = var.region

  template {
    template {
      service_account = google_service_account.pipeline_sa.email
      max_retries     = 1
      timeout         = "600s"

      containers {
        image = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.docker_repo.repository_id}/dbt:latest"
      }
    }
  }

  depends_on = [google_project_service.apis]
}

resource "google_project_service_identity" "workflows_agent" {
  provider = google-beta
  project  = var.project_id
  service  = "workflows.googleapis.com"

  depends_on = [google_project_service.apis]
}

resource "google_workflows_workflow" "pipeline_workflow" {
  name            = "imgw-pipeline-workflow"
  region          = var.region
  description     = "Hourly pipeline: parallel IMGW and GIOS ingestion -> dbt"
  service_account = google_service_account.pipeline_sa.email
  source_contents = file("${path.module}/workflow.yaml")

  depends_on = [
    google_project_service_identity.workflows_agent,
    google_cloud_run_v2_job.ingest_job,
    google_cloud_run_v2_job.gios_air_quality_ingest_job,
    google_cloud_run_v2_job.dbt_job
  ]
}

resource "google_cloud_scheduler_job" "hourly_trigger" {
  name        = "imgw-hourly-trigger"
  description = "Triggers parallel IMGW and GIOS ingestion, then dbt, every hour at minute 20"
  schedule    = "20 * * * *"
  time_zone   = "Europe/Warsaw"
  region      = var.region

  http_target {
    http_method = "POST"
    uri         = "https://workflowexecutions.googleapis.com/v1/${google_workflows_workflow.pipeline_workflow.id}/executions"

    oauth_token {
      service_account_email = google_service_account.pipeline_sa.email
    }
  }

  depends_on = [google_project_service.apis]
}
