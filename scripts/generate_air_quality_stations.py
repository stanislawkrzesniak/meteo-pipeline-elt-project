import requests
import pandas as pd

GIOS_STATIONS_URL = "https://api.gios.gov.pl/pjp-api/v1/rest/station/findAll?size=500"

try:
    response = requests.get(GIOS_STATIONS_URL, timeout=30)
    response.raise_for_status()

    data = response.json()

except requests.exceptions.HTTPError as err:
    print(f"HTTP error: {err} status code {err.response.status_code}")
except requests.exceptions.RequestException as err:
    print(f"Connection error: {err}")


stations = pd.DataFrame(data["Lista stacji pomiarowych"])
print(stations.head())
