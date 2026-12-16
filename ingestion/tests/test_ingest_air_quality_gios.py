import json
from datetime import UTC, datetime
from unittest.mock import Mock

import pytest
import requests

from src import ingest_air_quality_gios


def test_get_json_only_treats_http_400_as_empty_when_requested():
    response = Mock(status_code=400)
    response.raise_for_status.side_effect = requests.HTTPError("400 Bad Request")
    session = Mock()
    session.get.return_value = response

    with pytest.raises(requests.HTTPError):
        ingest_air_quality_gios.get_json(session, "https://example.test/stations")

    assert (
        ingest_air_quality_gios.get_json(
            session, "https://example.test/sensor-data", empty_on_400=True
        )
        == {}
    )
    response.raise_for_status.assert_called_once()
    response.json.assert_not_called()


def test_fetch_measurements_skips_sensor_with_http_400():
    station_response = Mock(status_code=200)
    station_response.json.return_value = {
        "Lista stacji pomiarowych": [{"Identyfikator stacji": 1}]
    }
    sensors_response = Mock(status_code=200)
    sensors_response.json.return_value = {
        "Lista stanowisk pomiarowych dla podanej stacji": [
            {"Identyfikator stanowiska": 2},
            {"Identyfikator stanowiska": 3},
        ]
    }
    empty_response = Mock(status_code=400)
    measurement_response = Mock(status_code=200)
    measurement_response.json.return_value = {
        "Lista danych pomiarowych": [
            {"Kod stanowiska": "station-3", "Data": "2026-12-16", "Wartość": 12.5}
        ]
    }
    session = Mock()
    session.get.side_effect = [
        station_response,
        sensors_response,
        empty_response,
        measurement_response,
    ]

    assert ingest_air_quality_gios.fetch_measurements(session) == [
        {
            "sensor_id": "3",
            "Kod stanowiska": "station-3",
            "Data": "2026-12-16",
            "Wartość": 12.5,
        }
    ]


def test_transform_to_ndjson_keeps_measurement_as_json():
    measurements = [
        {
            "sensor_id": "12345",
            "measurement": {"Data": "2026-12-16 12:00:00", "Wartość": 12.5},
        }
    ]
    ingested_at = datetime(2026, 12, 16, 13, 0, tzinfo=UTC)

    result = ingest_air_quality_gios.transform_to_ndjson(measurements, ingested_at)
    record = json.loads(result)

    assert record["sensor_id"] == "12345"
    assert record["measurement"]["Wartość"] == 12.5
    assert record["ingested_at"] == "2026-12-16T13:00:00+00:00"


def test_run_skips_upload_when_gios_has_no_measurements(monkeypatch):
    monkeypatch.setattr(ingest_air_quality_gios, "fetch_measurements", lambda session: [])

    def fail_upload(*args, **kwargs):
        raise AssertionError("unexpected upload")

    monkeypatch.setattr(
        ingest_air_quality_gios,
        "upload_bytes_to_gcs",
        fail_upload,
    )

    assert ingest_air_quality_gios.run() is None


def test_run_uploads_ndjson_and_loads_bigquery_table(monkeypatch):
    measurements = [
        {"sensor_id": "12345", "measurement": {"Data": "2026-12-16", "Wartość": 1}}
    ]
    uploads = []
    loaded_tables = []
    monkeypatch.setattr(
        ingest_air_quality_gios, "fetch_measurements", lambda session: measurements
    )

    def upload(bucket_name, blob_path, data, content_type):
        uploads.append((bucket_name, blob_path, data, content_type))
        return f"gs://{bucket_name}/{blob_path}"

    monkeypatch.setattr(ingest_air_quality_gios, "upload_bytes_to_gcs", upload)
    monkeypatch.setattr(
        ingest_air_quality_gios,
        "load_to_bigquery",
        lambda gcs_uri, table_id: loaded_tables.append((gcs_uri, table_id)),
    )

    gcs_uri = ingest_air_quality_gios.run()

    assert gcs_uri.startswith("gs://")
    assert uploads[0][1].endswith(".ndjson")
    assert uploads[0][3] == "application/x-ndjson"
    assert json.loads(uploads[0][2])["measurement"]["Wartość"] == 1
    assert loaded_tables == [
        (gcs_uri, f"{ingest_air_quality_gios.GCP_PROJECT_ID}.raw.air_quality_gios")
    ]
