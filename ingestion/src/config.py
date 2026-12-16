import os

IMGW_SYNOP_URL = os.getenv(
    "IMGW_SYNOP_URL",
    "https://danepubliczne.imgw.pl/api/data/synop"
)
IMGW_SYNOP_ARCHIVE_BASE_URL = os.getenv(
    "IMGW_SYNOP_ARCHIVE_BASE_URL",
    "https://danepubliczne.imgw.pl/data/dane_pomiarowo_obserwacyjne/dane_meteorologiczne/terminowe/synop/",
)

GCP_PROJECT_ID = os.environ["GCP_PROJECT_ID"]
GCS_BUCKET_NAME = os.environ["GCS_BUCKET_NAME"]
GIOS_API_BASE_URL = os.getenv(
    "GIOS_API_BASE_URL",
    "https://api.gios.gov.pl/pjp-api/v1/rest",
)
BQ_DATASET = os.getenv("BQ_DATASET", "raw")
BQ_TABLE_API = os.getenv("BQ_TABLE_API", "imgw_synop")
BQ_TABLE_CSV = os.getenv("BQ_TABLE_CSV", "imgw_synop_csv")
BQ_TABLE_GIOS = os.getenv("BQ_TABLE_GIOS", "air_quality_gios")