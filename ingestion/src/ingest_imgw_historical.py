# Ingesting historical IMGW synop data into gcs and BigQuery raw layer
import csv
from datetime import datetime, timezone
import io
import logging
import re
import zipfile
import click
from google.cloud import bigquery
import requests
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

from src.config import (
    BQ_DATASET,
    BQ_TABLE_CSV,
    GCP_PROJECT_ID,
    GCS_BUCKET_NAME,
    IMGW_SYNOP_ARCHIVE_BASE_URL,
)
from src.gcp_utils import load_records_to_bigquery, upload_bytes_to_gcs


logger = logging.getLogger(__name__)

CSV_COLUMN_INDEXES = {
    0: "kod_stacji",
    1: "nazwa_stacji",
    2: "rok",
    3: "miesiac",
    4: "dzien",
    5: "godzina",
    21: "zachmurzenie_ogolne",
    22: "status_zachmurzenie_ogolne",
    23: "kierunek_wiatru",
    24: "status_kierunek_wiatru",
    25: "predkosc_wiatru",
    26: "status_predkosc_wiatru",
    29: "temperatura",
    30: "status_temperatura",
    37: "wilgotnosc_wzgledna",
    38: "status_wilgotnosc_wzgledna",
    41: "cisnienie_stacja",
    42: "status_cisnienie_stacja",
    43: "cisnienie_morze",
    44: "status_cisnienie_morze",
    48: "opad_6h",
    49: "status_opad_6h",
}

RAW_CSV_SCHEMA = [
    bigquery.SchemaField(col_name, "STRING")
    for col_name in CSV_COLUMN_INDEXES.values()
] + [
    bigquery.SchemaField("source_file", "STRING"),
    bigquery.SchemaField("ingested_at", "TIMESTAMP"),
    bigquery.SchemaField("measured_at", "TIMESTAMP", mode="REQUIRED"),
]


def get_http_session() -> requests.Session:
    session = requests.Session()
    retries = Retry(total=3, backoff_factor=2, status_forcelist=[429, 500, 502, 503, 504])
    session.mount("https://", HTTPAdapter(max_retries=retries))
    return session


def get_previous_month(ref_date: datetime) -> tuple[int, int]:
    """Returns (year, month) for the previous calendar month."""
    if ref_date.month == 1:
        return ref_date.year - 1, 12
    return ref_date.year, ref_date.month - 1


def parse_zip_to_records(zip_bytes: bytes, source_filename: str, ingested_at: datetime) -> list[dict]:
    """Extracts CSV(s) from ZIP in memory, decodes cp1250, and returns a list of dicts."""
    ingested_iso = ingested_at.isoformat()
    records = []

    with zipfile.ZipFile(io.BytesIO(zip_bytes)) as zf:
        csv_files = [name for name in zf.namelist() if name.lower().endswith(".csv")]
        for csv_name in csv_files:
            with zf.open(csv_name) as f:
                text_stream = io.TextIOWrapper(f, encoding="cp1250", errors="replace")
                reader = csv.reader(text_stream)

                for row in reader:
                    if len(row) <= max(CSV_COLUMN_INDEXES.keys()):
                        continue

                    record = {
                        col_name: row[idx].strip() if row[idx].strip() != "" else None
                        for idx, col_name in CSV_COLUMN_INDEXES.items()
                    }
                    record["source_file"] = source_filename
                    record["ingested_at"] = ingested_iso
                    
                    measured_at_dt = datetime(
                        year=int(rok),
                        month=int(miesiac),
                        day=int(dzien),
                        hour=int(godzina),
                        tzinfo=timezone.utc,
                    )

                    record["measured_at"] = measured_at_dt.isoformat()
                    
                    records.append(record)

    return records


def ingest_single_zip(session: requests.Session, folder: str, zip_filename: str) -> None:
    """Downloads a single ZIP file, archives it in GCS, and loads records into BigQuery."""
    now = datetime.now(timezone.utc)
    url = f"{IMGW_SYNOP_ARCHIVE_BASE_URL}/{folder}/{zip_filename}"

    logger.info(f"Downloading {url}...")
    response = session.get(url, timeout=60)
    response.raise_for_status()
    zip_bytes = response.content

    # 1. Archiwizacja surowego ZIP w GCS
    gcs_path = f"synop_csv/period={folder}/{zip_filename}"
    upload_bytes_to_gcs(GCS_BUCKET_NAME, gcs_path, zip_bytes, content_type="application/zip")

    # 2. Parsowanie w pamięci i ładowanie do BigQuery
    records = parse_zip_to_records(zip_bytes, zip_filename, ingested_at=now)
    if not records:
        logger.warning(f"No valid records found in {zip_filename}, skipping BigQuery load.")
        return

    table_id = f"{GCP_PROJECT_ID}.{BQ_DATASET}.{BQ_TABLE_CSV}"
    load_records_to_bigquery(
        records=records,
        table_id=table_id,
        schema=RAW_CSV_SCHEMA,
        partition_field="measured_at",  # lub nazwa Twojej kolumny TIMESTAMP z czasem pomiaru
        partition_type=bigquery.TimePartitioningType.MONTH,
        cluster_fields=["kod_stacji", "measured_at"],
    )


def ingest_all_historical(session: requests.Session) -> None:
    """Crawls all period directories on IMGW server and ingests every *_s.zip archive."""
    logger.info("Starting full historical backfill from IMGW servers...")
    root_resp = session.get(f"{IMGW_SYNOP_ARCHIVE_BASE_URL}/", timeout=30)
    root_resp.raise_for_status()

    # Znajduje wszystkie podkatalogi okresów (np. 1966_1970/, 2001/, 2026/)
    folders = sorted(set(re.findall(r'href="(\d{4}(?:_\d{4})?)/"', root_resp.text)))
    logger.info(f"Found {len(folders)} period directories: {folders}")

    for folder in folders:
        folder_resp = session.get(f"{IMGW_SYNOP_ARCHIVE_BASE_URL}/{folder}/", timeout=30)
        folder_resp.raise_for_status()

        zip_files = sorted(set(re.findall(r'href="([^"]+_s\.zip)"', folder_resp.text)))
        logger.info(f"Folder {folder}: found {len(zip_files)} ZIP archives.")

        for zip_filename in zip_files:
            try:
                ingest_single_zip(session, folder, zip_filename)
            except Exception as exc:
                logger.error(f"Failed processing {folder}/{zip_filename}: {exc}")


@click.command()
@click.option("--all", "ingest_all", is_flag=True, help="Ingest all available historical data from IMGW.")
def main(ingest_all: bool) -> None:
    session = get_http_session()

    if ingest_all:
        ingest_all_historical(session)
    else:
        now = datetime.now(timezone.utc)
        year, month = get_previous_month(now)
        zip_filename = f"{year}_{month:02d}_s.zip"
        logger.info(f"Running monthly mode for previous month: {zip_filename}")
        ingest_single_zip(session, str(year), zip_filename)


if __name__ == "__main__":
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(message)s",
    )
    main()

