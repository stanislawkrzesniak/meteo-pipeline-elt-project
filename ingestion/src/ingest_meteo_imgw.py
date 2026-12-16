from datetime import datetime, timezone
import json
import logging
from google.cloud import bigquery, storage 
import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

from src.config import (
    GCP_PROJECT_ID,
    GCS_BUCKET_NAME,
    IMGW_SYNOP_URL,
    BQ_DATASET,
    BQ_TABLE_API
)

logger = logging.getLogger(__name__)

RAW_TABLE_SCHEMA = [
    bigquery.SchemaField("id_stacji", "STRING"),
    bigquery.SchemaField("stacja", "STRING"),
    bigquery.SchemaField("data_pomiaru", "STRING"),
    bigquery.SchemaField("godzina_pomiaru", "STRING"),
    bigquery.SchemaField("temperatura", "STRING"),
    bigquery.SchemaField("predkosc_wiatru", "STRING"),
    bigquery.SchemaField("kierunek_wiatru", "STRING"),
    bigquery.SchemaField("wilgotnosc_wzgledna", "STRING"),
    bigquery.SchemaField("suma_opadu", "STRING"),
    bigquery.SchemaField("cisnienie", "STRING"),
    bigquery.SchemaField("ingested_at", "TIMESTAMP"),
]

def fetch_imgw_data(url: str) -> list[dict]:
    """Pobiera dane z API IMGW z automatycznym ponawianiem w razie błędu sieciowego."""
    session = requests.Session()
    retries = Retry(
        total=3,
        backoff_factor=2,
        status_forcelist=[429, 500, 502, 503, 504],
    )
    session.mount("https://", HTTPAdapter(max_retries=retries))

    logger.info(f"Downloading data from {url}...")
    response = session.get(url, timeout=20)
    response.raise_for_status()

    data = response.json()
    if not isinstance(data, list) or len(data) == 0:
        raise ValueError("API IMGW invalid or empty response.")

    logger.info(f"Downloaded {len(data)} records.")
    return data


def transform_to_ndjson(records: list[dict], ingested_at: datetime) -> str:
    """Dodaje znacznik czasu pobrania i konwertuje tablicę JSON do formatu NDJSON."""
    ingested_iso = ingested_at.isoformat()
    lines = []
    for record in records:
        enriched = {**record, "ingested_at": ingested_iso}
        lines.append(json.dumps(enriched, ensure_ascii=False))
    return "\n".join(lines)


def upload_to_gcs(bucket_name: str, blob_path: str, content: str) -> str:
    """Zapisuje plik NDJSON w Google Cloud Storage i zwraca jego pełny adres gs://."""
    client = storage.Client(project=GCP_PROJECT_ID)
    bucket = client.bucket(bucket_name)
    blob = bucket.blob(blob_path)
    blob.upload_from_string(content, content_type="application/x-ndjson")

    gcs_uri = f"gs://{bucket_name}/{blob_path}"
    logger.info(f"Saved raw file in GCS: {gcs_uri}")
    return gcs_uri

def load_to_bigquery(gcs_uri: str, table_id: str) -> None:
    """Loads NDJSON file to GCS to partitioned table in BigQuery."""
    client = bigquery.Client(project=GCP_PROJECT_ID)
    job_config = bigquery.LoadJobConfig(
        schema=RAW_TABLE_SCHEMA,
        source_format=bigquery.SourceFormat.NEWLINE_DELIMITED_JSON,
        write_disposition=bigquery.WriteDisposition.WRITE_APPEND,
        ignore_unknown_values=True,
        time_partitioning=bigquery.TimePartitioning(
            type_=bigquery.TimePartitioningType.DAY,
            field="ingested_at",
        ),
        clustering_fields=["id_stacji"],
    )

    logger.info(f"Ingesting data from {gcs_uri} to {table_id}...")
    load_job = client.load_table_from_uri(gcs_uri, table_id, job_config=job_config)
    load_job.result()  
    logger.info(f"successfully ingested to {table_id}.")

def run() -> str:
    now = datetime.now(timezone.utc)
    records = fetch_imgw_data(IMGW_SYNOP_URL)
    ndjson_data = transform_to_ndjson(records, ingested_at=now)

    blob_path = (
        f"synop/dt={now.strftime('%Y-%m-%d')}/"
        f"hr={now.strftime('%H')}/"
        f"synop_{now.strftime('%Y%m%d_%H%M%S')}.json"
    )
    gcs_uri = upload_to_gcs(GCS_BUCKET_NAME, blob_path, ndjson_data)

    table_id = f"{GCP_PROJECT_ID}.{BQ_DATASET}.{BQ_TABLE_API}"
    load_to_bigquery(gcs_uri, table_id)

if __name__ == "__main__":
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(message)s",
    )

    run()
