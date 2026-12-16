import requests
import pandas as pd

IMGW_STATIONS_URL = "https://klimat.imgw.pl/json/stacje.json"


try:
    response = requests.get(IMGW_STATIONS_URL, timeout=30)
    response.raise_for_status()

    data = response.json()

except requests.exceptions.HTTPError as err:
    print(f"HTTP error: {err} status code {err.response.status_code}")
except requests.exceptions.RequestException as err:
    print(f"Connection error: {err}")


df = pd.DataFrame(data)
print(df.head())

COLS_MAP = {
    "kod stacji": "station_code",
    "kod 9-znakowy": "station_code_9",
    "nazwa stacji": "station_name",
    "rodzaj stacji": "station_type",
    "latitude": "latitude",
    "longitude": "longitude",
    "wysokość [m npm]": "elevation_m",
    "data_od": "valid_from",
    "data_do": "valid_to"
}

df_selected = (
    df[list(COLS_MAP.keys())]
    .rename(columns=COLS_MAP)
    .astype("string")
    .map(lambda x: x.strip() if pd.notna(x) else x)
    .replace("", pd.NA)
)

for col in ["latitude", "longitude"]:
    df_selected[col] = df_selected[col].str.replace(",", ".")


df_selected = df_selected.loc[df_selected["station_name"] != '', :]


mask = df_selected["valid_from"].str.len() != 10
df_selected.loc[mask, "valid_from"] = df_selected.loc[mask,
                                                      "valid_from"] + "-01-01"

mask = df_selected["valid_to"].str.len() == 4
df_selected.loc[mask, "valid_to"] = (
    df_selected.loc[mask, "valid_to"].astype(int) - 1).astype(str) + "-12-31"

scd_cols = [
    "station_code",
    "station_code_9",
    "station_name",
    "station_type",
    "latitude",
    "longitude",
    "elevation_m"
]

scd_df = df_selected.sort_values(
    by=["station_code", "valid_from"]).reset_index(drop=True)

is_new_version = (scd_df[scd_cols] != scd_df[scd_cols].shift()).any(axis=1)
scd_df["version_group"] = is_new_version.cumsum()

scd_collapsed = (
    scd_df.groupby(["version_group"] + scd_cols, as_index=False, dropna=False)
    .agg(
        valid_from=("valid_from", "min"),
        valid_to=("valid_to", lambda s: None if s.isna().any() else s.max())
    )
    .drop(columns=["version_group"])
)


scd_collapsed.to_csv(
    "../dbt/meteo_air_condition/seeds/dim_imgw_stations_scd.csv", index=False, encoding="utf-8"
)
