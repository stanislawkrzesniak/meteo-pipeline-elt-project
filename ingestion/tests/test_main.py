from datetime import datetime, timezone
import json
from src.main import transform_to_ndjson


def test_transform_to_ndjson():
    sample_records = [
        {"id_stacji": "12295", "stacja": "Białystok", "temperatura": "4.5"},
        {"id_stacji": "12375", "stacja": "Warszawa", "temperatura": "6.1"},
    ]
    ts = datetime(2026, 12, 9, 16, 0, 0, tzinfo=timezone.utc)

    result = transform_to_ndjson(sample_records, ts)
    lines = result.strip().split("\n")

    assert len(lines) == 2
    first_row = json.loads(lines[0])
    assert first_row["stacja"] == "Białystok"
    assert first_row["ingested_at"] == "2026-12-09T16:00:00+00:00"
