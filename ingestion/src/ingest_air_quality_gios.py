import json
import logging
from datetime import UTC, datetime

import requests
from google.cloud import bigquery
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

from src.config import (
    BQ_DATASET,
    BQ_TABLE_GIOS,
    GCP_PROJECT_ID,
    GCS_BUCKET_NAME,
    GIOS_API_BASE_URL,
)
from src.gcp_utils import upload_bytes_to_gcs

logger = logging.getLogger(__name__)

REQUEST_TIMEOUT_SECONDS = 30
PAGE_SIZE = 500
MEASUREMENTS_TABLE_SCHEMA = [
    bigquery.SchemaField("sensor_id", "STRING"),
    bigquery.SchemaField("ingested_at", "TIMESTAMP"),
    bigquery.SchemaField("Kod stanowiska", "STRING"),
    bigquery.SchemaField("Data", "STRING"),
    bigquery.SchemaField("Wartość", "STRING"),
]


def get_http_session() -> requests.Session:
    session = requests.Session()
    retries = Retry(
        total=3,
        backoff_factor=1,
        status_forcelist=[429, 500, 502, 503, 504],
    )
    session.mount("https://", HTTPAdapter(max_retries=retries))
    return session


def get_json(
    session: requests.Session, url: str, *, empty_on_400: bool = False
) -> dict:
    response = session.get(url, timeout=REQUEST_TIMEOUT_SECONDS)
    if response.status_code == 400 and empty_on_400:
        logger.warning("GIOS sensor data request returned HTTP 400; skipping %s.", url)
        return {}
    response.raise_for_status()
    payload = response.json()
    if not isinstance(payload, dict):
        raise TypeError(f"Expected a JSON object from GIOS API: {url}")
    return payload


def fetch_measurements(session: requests.Session) -> list[dict]:
    stations_url = f"{GIOS_API_BASE_URL}/station/findAll?size={PAGE_SIZE}"
    stations_payload = get_json(session, stations_url)
    stations = stations_payload.get("Lista stacji pomiarowych")
    if not isinstance(stations, list):
        raise TypeError("GIOS station response is missing its station list.")

    measurements = []
    for station in stations:
        station_id = station.get("Identyfikator stacji")
        if station_id is None:
            raise ValueError("GIOS station response contains a station without an ID.")

        sensors_url = (
            f"{GIOS_API_BASE_URL}/station/sensors/{station_id}?size={PAGE_SIZE}"
        )
        sensors_payload = get_json(session, sensors_url)

        sensors = sensors_payload.get("Lista stanowisk pomiarowych dla podanej stacji")
        if not isinstance(sensors, list):
            raise TypeError(f"GIOS sensor response is invalid for station {station_id}.")

        for sensor in sensors:
            sensor_id = sensor.get("Identyfikator stanowiska")
            if sensor_id is None:
                raise ValueError(f"GIOS sensor for station {station_id} has no ID.")

            data_url = f"{GIOS_API_BASE_URL}/data/getData/{sensor_id}?size={PAGE_SIZE}"
            data_payload = get_json(session, data_url, empty_on_400=True)
            if not data_payload:
                continue
            sensor_measurements = data_payload.get("Lista danych pomiarowych")
            if not isinstance(sensor_measurements, list):
                raise TypeError(f"GIOS measurement response is invalid for sensor {sensor_id}.")

            measurements.extend(
                {"sensor_id": str(sensor_id), **measurement}
                for measurement in sensor_measurements
            )

    logger.info("Fetched %d measurements from GIOS.", len(measurements))
    return measurements


def transform_to_ndjson(
    measurements: list[dict], ingested_at: datetime
) -> str:
    ingested_iso = ingested_at.isoformat()
    return "\n".join(
        json.dumps(
            {
                **record,
                "ingested_at": ingested_iso,
            },
            ensure_ascii=False,
        )
        for record in measurements
    )


def load_to_bigquery(gcs_uri: str, table_id: str) -> None:
    client = bigquery.Client(project=GCP_PROJECT_ID)
    job_config = bigquery.LoadJobConfig(
        schema=MEASUREMENTS_TABLE_SCHEMA,
        source_format=bigquery.SourceFormat.NEWLINE_DELIMITED_JSON,
        write_disposition=bigquery.WriteDisposition.WRITE_APPEND,
        time_partitioning=bigquery.TimePartitioning(
            type_=bigquery.TimePartitioningType.DAY,
            field="ingested_at",
        ),
        clustering_fields=["sensor_id"],
    )

    logger.info("Loading GIOS measurements from %s to %s.", gcs_uri, table_id)
    load_job = client.load_table_from_uri(gcs_uri, table_id, job_config=job_config)
    load_job.result()
    logger.info("Loaded GIOS measurements into %s.", table_id)


def run() -> str | None:
    ingested_at = datetime.now(UTC)
    measurements = fetch_measurements(get_http_session())
    if not measurements:
        logger.warning("GIOS returned no measurements; skipping GCS and BigQuery load.")
        return None

    ndjson = transform_to_ndjson(measurements, ingested_at)
    blob_path = (
        f"air_quality_gios/dt={ingested_at:%Y-%m-%d}/"
        f"hr={ingested_at:%H}/gios_{ingested_at:%Y%m%d_%H%M%S}.ndjson"
    )
    gcs_uri = upload_bytes_to_gcs(
        GCS_BUCKET_NAME,
        blob_path,
        ndjson,
        content_type="application/x-ndjson",
    )
    table_id = f"{GCP_PROJECT_ID}.{BQ_DATASET}.{BQ_TABLE_GIOS}"
    load_to_bigquery(gcs_uri, table_id)
    return gcs_uri


if __name__ == "__main__":
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(message)s",
    )
    run()
