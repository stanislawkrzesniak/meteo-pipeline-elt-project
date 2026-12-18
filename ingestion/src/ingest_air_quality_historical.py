import io
import os
import re
import zipfile
from urllib.parse import urljoin
import logging
from datetime import datetime, timezone

import pandas as pd
import requests
from bs4 import BeautifulSoup
from google.cloud import bigquery, storage

from src.config import (
    GIOS_ARCHIVE_BASE_URL,
    GCS_GIOS_PREFIX,
    GCS_BUCKET_NAME,
    BQ_TABLE_GIOS_HISTORICAL,
    BQ_DATASET,
    GCP_PROJECT_ID
)

logger = logging.getLogger(__name__)

BQ_TABLE_ID = f"{GCP_PROJECT_ID}.{BQ_DATASET}.{BQ_TABLE_GIOS_HISTORICAL}"
YEARS_FILTER = os.getenv("YEARS_FILTER", "")  # e.g. "2023,2024,2025" or empty for all years

# Raw BigQuery schema: all columns as STRING for resilient ELT ingestion
RAW_BQ_SCHEMA = [
    bigquery.SchemaField("czas_pomiaru", "STRING", mode="NULLABLE"),
    bigquery.SchemaField("kod_stacji", "STRING", mode="NULLABLE"),
    bigquery.SchemaField("kod_stanowiska", "STRING", mode="NULLABLE"),
    bigquery.SchemaField("wskaznik", "STRING", mode="NULLABLE"),
    bigquery.SchemaField("czas_usredniania", "STRING", mode="NULLABLE"),
    bigquery.SchemaField("jednostka", "STRING", mode="NULLABLE"),
    bigquery.SchemaField("wartosc", "STRING", mode="NULLABLE"),
    bigquery.SchemaField("plik_zrodlowy", "STRING", mode="NULLABLE"),
    bigquery.SchemaField("ingested_at", "TIMESTAMP"),
]


def get_gios_links(years_filter: list[str]) -> list[str]:
    """Scrape archive links for measurement results from the GIOŚ portal."""
    resp = requests.get(GIOS_ARCHIVE_BASE_URL, timeout=30)
    resp.raise_for_status()
    soup = BeautifulSoup(resp.text, "html.parser")

    links = []
    for a in soup.find_all("a", href=True):
        text = a.get_text(strip=True)
        if "Wyniki pomiarów" not in text:
            continue
        if years_filter and not any(y in text for y in years_filter):
            continue
        links.append(urljoin(GIOS_ARCHIVE_BASE_URL, a["href"]))
    return list(dict.fromkeys(links))


def stream_zip_to_gcs(file_url: str, bucket: storage.Bucket, GCS_GIOS_PREFIX: str) -> str:
    """Stream the original .zip archive from GIOŚ directly into GCS and return the blob path."""
    with requests.get(file_url, stream=True, timeout=300) as r:
        r.raise_for_status()

        cd = r.headers.get("Content-Disposition", "")
        match = re.search(r'filename="?([^";]+)"?', cd)
        zip_name = match.group(1) if match else f"{file_url.split('/')[-1]}.zip"
        blob_path = f"{GCS_GIOS_PREFIX}{zip_name}"
        blob = bucket.blob(blob_path)

        if blob.exists():
            logger.info(f"Skipped download (already exists in GCS): gs://{bucket.name}/{blob_path}")
            return blob_path

        with blob.open("wb", chunk_size=8 * 1024 * 1024, content_type="application/zip") as gcs_file:
            for chunk in r.iter_content(chunk_size=8 * 1024 * 1024):
                if chunk:
                    gcs_file.write(chunk)

        logger.info(f"Uploaded raw archive: gs://{bucket.name}/{blob_path}")
        return blob_path


def parse_excel_to_df(file_bytes: bytes, excel_name: str,ingest_at: datetime) -> pd.DataFrame:
    """
    Parse a GIOŚ Excel sheet into a long-format DataFrame with all values preserved as strings.
    Handles both legacy 3-row headers and newer 5-row headers (with 'Kod stanowiska' and 'Jednostka').
    """
    engine = "openpyxl" if excel_name.lower().endswith(".xlsx") else "xlrd"
    raw_df = pd.read_excel(io.BytesIO(file_bytes), header=None, engine=engine)

    if raw_df.empty or len(raw_df) < 4:
        return pd.DataFrame()

    header_map = {}
    data_start_idx = None

    # Dynamically detect header rows and the first timestamp row
    for idx in range(min(15, len(raw_df))):
        first_cell = str(raw_df.iloc[idx, 0]).strip().lower()

        if "kod stacji" in first_cell:
            header_map["kod_stacji"] = idx
        elif "kod stanowiska" in first_cell:
            header_map["kod_stanowiska"] = idx
        elif "wskaźnik" in first_cell or "parametr" in first_cell:
            header_map["wskaznik"] = idx
        elif "czas uśredniania" in first_cell:
            header_map["czas_usredniania"] = idx
        elif "jednostka" in first_cell:
            header_map["jednostka"] = idx
        else:
            if idx >= 2 and pd.notna(pd.to_datetime(raw_df.iloc[idx, 0], errors="coerce")):
                data_start_idx = idx
                break

    if data_start_idx is None:
        return pd.DataFrame()

    # Fallback for oldest files (e.g. 2000-2014) missing row labels in column A
    if "kod_stacji" not in header_map:
        header_map["kod_stacji"] = 0
        if data_start_idx >= 2:
            header_map["wskaznik"] = 1
        if data_start_idx >= 3:
            header_map["czas_usredniania"] = 2

    # Build column metadata lookup
    meta_records = []
    for col_idx in range(1, raw_df.shape[1]):
        def get_meta(key: str):
            row_idx = header_map.get(key)
            if row_idx is None:
                return None
            val = str(raw_df.iloc[row_idx, col_idx]).strip()
            return None if not val or val.lower() == "nan" else val

        station = get_meta("kod_stacji")
        if not station:
            continue

        meta_records.append({
            "col_id": col_idx,
            "kod_stacji": station,
            "kod_stanowiska": get_meta("kod_stanowiska"),
            "wskaznik": get_meta("wskaznik"),
            "czas_usredniania": get_meta("czas_usredniania"),
            "jednostka": get_meta("jednostka"),
        })

    if not meta_records:
        return pd.DataFrame()

    meta_df = pd.DataFrame(meta_records)

    # Slice measurement rows and melt wide table into long format
    valid_col_ids = [0] + meta_df["col_id"].tolist()
    data_df = raw_df.iloc[data_start_idx:, valid_col_ids].copy()
    data_df = data_df.rename(columns={0: "czas_pomiaru"})

    # Filter out non-timestamp footer rows (e.g. Min/Max/Avg summaries) while keeping string format
    parsed_ts = pd.to_datetime(data_df["czas_pomiaru"], errors="coerce")
    data_df = data_df[parsed_ts.notna()].copy()
    data_df["czas_pomiaru"] = (
        parsed_ts[parsed_ts.notna()]
        .dt.tz_localize("Etc/GMT-1")  # CET time
        .dt.tz_convert("UTC")
    )

    long_df = data_df.melt(id_vars=["czas_pomiaru"], var_name="col_id", value_name="wartosc")

    # Preserve raw measurement values as strings, dropping only empty cells
    long_df = long_df[long_df["wartosc"].notna()].copy()
    long_df["wartosc"] = long_df["wartosc"].astype(str).str.strip()
    long_df = long_df[~long_df["wartosc"].isin(["", "nan", "None", "NaN"])]

    # Join column metadata and attach source filename
    result_df = long_df.merge(meta_df, on="col_id", how="inner").drop(columns=["col_id"])
    result_df["plik_zrodlowy"] = excel_name
    result_df["ingested_at"] = ingest_at.isoformat()

    cols_order = [
        "czas_pomiaru",
        "kod_stacji",
        "kod_stanowiska",
        "wskaznik",
        "czas_usredniania",
        "jednostka",
        "wartosc",
        "plik_zrodlowy",
        "ingested_at"
    ]
    return result_df[cols_order]


def load_zip_from_gcs_to_bq(
    gcs_bucket: storage.Bucket,
    zip_blob_path: str,
    bq_client: bigquery.Client,
    table_id: str,
):
    """Stream a .zip archive from GCS, parse contained Excel sheets, and load into BigQuery."""  
    blob = gcs_bucket.blob(zip_blob_path)

    job_config = bigquery.LoadJobConfig(
        schema=RAW_BQ_SCHEMA,
        write_disposition=bigquery.WriteDisposition.WRITE_APPEND,
        time_partitioning=bigquery.TimePartitioning(
        type_=bigquery.TimePartitioningType.MONTH,
        field="czas_pomiaru",
        ),
    clustering_fields=["kod_stacji", "wskaznik", "czas_pomiaru"],
    )

    now = datetime.now(timezone.utc)

    with blob.open("rb") as gcs_stream:
        with zipfile.ZipFile(gcs_stream, "r") as zf:
            for member in zf.namelist():
                if not member.lower().endswith((".xlsx", ".xls")) or member.startswith("__MACOSX"):
                    continue

                logger.info(f"  -> Parsing sheet: {member}")
                excel_bytes = zf.read(member)
                df = parse_excel_to_df(excel_bytes, member, ingest_at=now)

                if df.empty:
                    logger.info(f"  -> Skipped empty sheet: {member}")
                    continue

                job = bq_client.load_table_from_dataframe(df, table_id, job_config=job_config)
                job.result()
                logger.info(f"  -> Loaded {job.output_rows} rows from {member} into {table_id}")


def main():
    years = [y.strip() for y in YEARS_FILTER.split(",") if y.strip()]
    links = get_gios_links(years)

    gcs_client = storage.Client()
    bq_client = bigquery.Client()
    bucket = gcs_client.bucket(GCS_BUCKET_NAME)

    for file_url in links:
        
        zip_blob_path = stream_zip_to_gcs(file_url, bucket, GCS_GIOS_PREFIX)
        load_zip_from_gcs_to_bq(bucket, zip_blob_path, bq_client, BQ_TABLE_ID)


if __name__ == "__main__":
    
    logging.basicConfig(
        level=logging.INFO,
        format="%(asctime)s [%(levelname)s] %(message)s",
    )
    main()
