import io
import logging
from datetime import datetime, timezone

import pandas as pd
import requests
from google.cloud import bigquery, storage

from src.config import (
    BQ_DATASET,
    GCP_PROJECT_ID,
    GCS_BUCKET_NAME,
    GCS_GIOS_METADATA_PREFIX,
    GIOS_METADATA_PATH,
)

# --- LOGGING CONFIGURATION ---
logging.basicConfig(
    level=logging.INFO, format="%(asctime)s - %(levelname)s - %(message)s"
)
logger = logging.getLogger(__name__)

# Mapping Excel sheets to target BigQuery table names
SHEETS_TO_LOAD = {
    0: "gios_metadata_stations",  # first sheet: Stations
    1: "gios_metadata_sensors",  # second sheet: Sensors/Measurement points
}

storage_client = storage.Client(project=GCP_PROJECT_ID)
bq_client = bigquery.Client(project=GCP_PROJECT_ID)
bucket = storage_client.bucket(GCS_BUCKET_NAME)
ingested_at = datetime.now(timezone.utc).isoformat()

response = requests.get(GIOS_METADATA_PATH, timeout=30)
response.raise_for_status()

# Opakowanie surowych bajtów w strumień w pamięci
excel_bytes = io.BytesIO(response.content)

for sheet_idx, table_name in SHEETS_TO_LOAD.items():
    # 1. Read sheet as plain strings (STRING)
    excel_bytes.seek(0)  # Cofnięcie kursora na początek przed każdym odczytem arkusza
    df = pd.read_excel(excel_bytes, sheet_name=sheet_idx, dtype=str)
    df["ingested_at"] = ingested_at

    # 2. Convert to Parquet in-memory and upload to GCS
    parquet_buffer = io.BytesIO()
    df.to_parquet(parquet_buffer, index=False)
    parquet_buffer.seek(0)  # Cofnięcie kursora przed wysłaniem

    gcs_blob_path = f"{GCS_GIOS_METADATA_PREFIX}{table_name}.parquet"
    blob = bucket.blob(gcs_blob_path)
    blob.upload_from_file(
        parquet_buffer, content_type="application/octet-stream"
    )

    gcs_uri = f"gs://{GCS_BUCKET_NAME}/{gcs_blob_path}"
    logger.info("Uploaded to GCS: %s", gcs_uri)

    # 3. Load from GCS to BigQuery (overwrite raw table)
    table_id = f"{GCP_PROJECT_ID}.{BQ_DATASET}.{table_name}"
    job_config = bigquery.LoadJobConfig(
        source_format=bigquery.SourceFormat.PARQUET,
        write_disposition=bigquery.WriteDisposition.WRITE_TRUNCATE,
        column_name_character_map="V2",
    )

    load_job = bq_client.load_table_from_uri(
        gcs_uri, table_id, job_config=job_config
    )
    load_job.result()  # wait for the load job to complete
    logger.info("Loaded %d rows into %s", load_job.output_rows, table_id)
