import os

GCP_PROJECT_ID = os.environ["GCP_PROJECT_ID"]
GCS_BUCKET_NAME = os.environ["GCS_BUCKET_NAME"]

# IMGW meteo data urls
IMGW_SYNOP_URL = os.getenv(
    "IMGW_SYNOP_URL",
    "https://danepubliczne.imgw.pl/api/data/synop"
)
IMGW_SYNOP_ARCHIVE_BASE_URL = os.getenv(
    "IMGW_SYNOP_ARCHIVE_BASE_URL",
    "https://danepubliczne.imgw.pl/data/dane_pomiarowo_obserwacyjne/dane_meteorologiczne/terminowe/synop/",
)

# GIOŚ air quality data urls
GIOS_API_BASE_URL = os.getenv(
    "GIOS_API_BASE_URL",
    "https://api.gios.gov.pl/pjp-api/v1/rest",
)
GIOS_ARCHIVE_BASE_URL = os.getenv("GIOS_ARCHIVE_BASE_URL", "https://powietrze.gios.gov.pl/pjp/archives")
GIOS_METADATA_PATH = os.getenv("GIOS_METADATA_PATH", f"{GIOS_ARCHIVE_BASE_URL}/downloadFile/643 ") 
GCS_GIOS_PREFIX = os.getenv("GCS_GIOS_PREFIX", "gios/measurement_results_historical/")
GCS_GIOS_METADATA_PREFIX = os.getenv("GCS_GIOS_METADATA_PREFIX", "gios/metadata/")

# BigQuery dataset and tables names
BQ_DATASET = os.getenv("BQ_DATASET", "raw")
BQ_TABLE_API = os.getenv("BQ_TABLE_API", "imgw_synop")
BQ_TABLE_CSV = os.getenv("BQ_TABLE_CSV", "imgw_synop_csv")
BQ_TABLE_GIOS = os.getenv("BQ_TABLE_GIOS", "air_quality_gios")
BQ_TABLE_GIOS_HISTORICAL = os.getenv("BQ_TABLE_GIOS_HISTORICAL", "air_quality_gios_historical")
