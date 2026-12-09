variable "project_id" {
  description = "Google Cloud project ID"
  type        = string
}

variable "region" {
  description = "Region in GCP (default us_east1 South Carolina)"
  type        = string
  default     = "us_east1"
}

variable "bucket_name" {
  description = "Globally unique GCS bucket name for raw data"
  type        = string
}

variable "default_storage_class" {
  description = "Deafult storage class for new files in GCS"
  type        = string
  default     = "STANDARD"

  validation {
    condition     = contains(["STANDARD", "NEARLINE", "COLDLINE", "ARCHIVE"], var.default_storage_class)
    error_message = "Available values for default_storage_class: STANDARD, NEARLINE, COLDLINE or ARCHIVE."
  }
}

variable "archive_after_days" {
  description = "Number of days after which raw JSON files in GCS are moved to a cheaper storage class"
  type        = number
  default     = 180
}

variable "archive_storage_class" {
  description = "GCS Storage class for older files"
  type        = string
  default     = "NEARLINE"

  validation {
    condition     = contains(["NEARLINE", "COLDLINE", "ARCHIVE"], var.archive_storage_class)
    error_message = "Available values for default_storage_class: STANDARD, NEARLINE, COLDLINE or ARCHIVE."
  }
}
