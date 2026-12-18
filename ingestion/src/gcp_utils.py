import logging
from google.cloud import bigquery, storage

from src.config import GCP_PROJECT_ID

logger = logging.getLogger(__name__)


def upload_bytes_to_gcs(
    bucket_name: str,
    blob_path: str,
    data: bytes | str,
    content_type: str = "application/octet-stream",
) -> str:
    """Uploads raw bytes or string content to GCS and returns its gs:// URI."""
    client = storage.Client(project=GCP_PROJECT_ID)
    bucket = client.bucket(bucket_name)
    blob = bucket.blob(blob_path)
    blob.upload_from_string(data, content_type=content_type)

    gcs_uri = f"gs://{bucket_name}/{blob_path}"
    logger.info(f"Uploaded file to GCS: {gcs_uri}")
    return gcs_uri


def load_records_to_bigquery(
    records: list[dict],
    table_id: str,
    schema: list[bigquery.SchemaField],
    partition_field: str = "ingested_at",
    partition_type: bigquery.TimePartitioningType = bigquery.TimePartitioningType.DAY,
    cluster_fields: list[str] | None = None,
) -> None:
    """Loads a list of Python dicts from memory directly into a partitioned BigQuery table."""
    client = bigquery.Client(project=GCP_PROJECT_ID)
    job_config = bigquery.LoadJobConfig(
        schema=schema,
        write_disposition=bigquery.WriteDisposition.WRITE_APPEND,
        ignore_unknown_values=True,
        time_partitioning=bigquery.TimePartitioning(
            type_=partition_type,
            field=partition_field,
        ),
        clustering_fields=cluster_fields or ["kod_stacji"],
    )

    logger.info(f"Loading {len(records)} records directly into {table_id}...")
    load_job = client.load_table_from_json(records, table_id, job_config=job_config)
    load_job.result()
    logger.info(f"Successfully loaded {len(records)} records into {table_id}.")
