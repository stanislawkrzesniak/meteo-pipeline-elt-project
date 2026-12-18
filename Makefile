# Load environment variables from .env file (if present)
-include .env
export

# Default settings (can be overridden in .env)
GCP_PROJECT_ID ?= meteo-data-platform
REGION         ?= us-east1
REPO_NAME      ?= imgw-repo
IMAGE_TAG      ?= latest

INGEST_IMAGE = $(REGION)-docker.pkg.dev/$(GCP_PROJECT_ID)/$(REPO_NAME)/ingestion:$(IMAGE_TAG)
DBT_IMAGE    = $(REGION)-docker.pkg.dev/$(GCP_PROJECT_ID)/$(REPO_NAME)/dbt:$(IMAGE_TAG)

.PHONY: help setup tf-init tf-plan tf-apply tf-destroy build-push run-ingest run-gios run-dbt run-workflow test lint dbt-local

help: ## Display the list of available commands
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-18s\033[0m %s\n", $$1, $$2}'

# --- LOCAL ENVIRONMENT & CODE QUALITY (UV) ---
setup: ## Install local dependencies via uv and configure Docker auth for GCP
	cd ingestion && uv sync
	cd dbt_modelling && uv sync
	gcloud auth configure-docker $(REGION)-docker.pkg.dev --quiet

lint: ## Check Python code quality (ruff)
	cd ingestion && uv run ruff check .

test: ## Run Python unit tests (pytest)
	cd ingestion && uv run pytest

# --- TERRAFORM (INFRASTRUCTURE) ---
tf-init: ## Initialize Terraform
	cd terraform && terraform init

tf-plan: ## Preview GCP infrastructure changes
	cd terraform && terraform plan

tf-apply: ## Provision/update GCP infrastructure
	cd terraform && terraform apply -auto-approve

tf-destroy: ## Tear down all GCP infrastructure (cost protection)
	cd terraform && terraform destroy

# --- DOCKER & ARTIFACT REGISTRY ---
build-push: ## Build and push both Docker images to GCP Artifact Registry
	docker build -t $(INGEST_IMAGE) ./ingestion
	docker push $(INGEST_IMAGE)
	docker build -t $(DBT_IMAGE) ./dbt_modelling
	docker push $(DBT_IMAGE)

# --- HISTORICAL INGESTION ---
run-gios-historical:
	cd ingestion && uv run python -m src.ingest_air_quality_historical

# --- CLOUD PIPELINE EXECUTION ---
run-ingest: ## Manually trigger the IMGW ingestion job in Cloud Run
	gcloud run jobs execute imgw-ingest-job --region=$(REGION) --wait

run-gios: ## Manually trigger the GIOS air quality ingestion job in Cloud Run
	gcloud run jobs execute gios-air-quality-ingest-job --region=$(REGION) --wait

run-dbt: ## Manually trigger the dbt transformation job in Cloud Run
	gcloud run jobs execute dbt-transform-job --region=$(REGION) --wait

run-workflow: ## Manually trigger the end-to-end Cloud Workflow
	gcloud workflows run imgw-pipeline-workflow --location=$(REGION)

# --- LOCAL DBT (UV) ---
dbt-local: ## Run dbt models and tests locally against BigQuery
	cd dbt_modelling && uv run dbt build --profiles-dir .
