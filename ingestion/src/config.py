import os

IMGW_SYNOP_URL = os.getenv(
    "IMGW_SYNOP_URL", "https://danepubliczne.imgw.pl/api/data/synop"
)
GCP_PROJECT_ID = os.environ["GCP_PROJECT_ID"]
GCS_BUCKET_NAME = os.environ["GCS_BUCKET_NAME"]
BQ_DATASET = os.getenv("BQ_DATASET", "raw")
BQ_TABLE = os.getenv("BQ_TABLE", "imgw_synop")
