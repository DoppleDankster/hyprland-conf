#!/usr/bin/env bash
# Prints current weather as one JSON line, e.g.
#   {"desc":"overcast clouds","icon":"04d","temp":3,"unit":"C"}
# "icon" is OpenWeather's condition code (d = day, n = night); the bar maps it to an icon.
#
#   weather.sh forecast  ->  daily summary built from the free 5-day / 3-hour forecast:
#   [{"day":"Sun","date":"20 Dec","min":2,"max":7,"icon":"04d","desc":"overcast clouds"}, …]
#   min/max = lowest/highest of the day; icon/desc = the reading closest to 13:00 local time.
# The API key comes from the GNOME keyring; city id and units from .env next to this script.
# Store/replace the key with:
#   secret-tool store --label="Bar: OpenWeather API key" service quickshell-bar key openweather
set -euo pipefail

dir="$(dirname "$(readlink -f "$0")")"
# shellcheck source=/dev/null
source "$dir/.env"   # OPENWEATHER_CITY_ID, OPENWEATHER_UNIT

key="$(secret-tool lookup service quickshell-bar key openweather)"
[ -n "$key" ] || { echo "weather.sh: OpenWeather key missing from keyring" >&2; exit 1; }

unit="${OPENWEATHER_UNIT:-metric}"
sym="C"; [ "$unit" = "imperial" ] && sym="F"

if [ "${1:-}" = "forecast" ]; then
    curl -sf --max-time 10 \
        "https://api.openweathermap.org/data/2.5/forecast?APPID=${key}&id=${OPENWEATHER_CITY_ID}&units=${unit}" \
      | jq -c '
          .city.timezone as $tz
          | [.list[] | . + {local: (.dt + $tz)}
                     | . + {date: (.local | strftime("%Y-%m-%d")), hour: (.local | strftime("%H") | tonumber)}]
          | group_by(.date)
          | map({
              day:  (.[0].local | strftime("%a")),
              date: (.[0].local | strftime("%d %b")),
              min:  (map(.main.temp_min) | min | round),
              max:  (map(.main.temp_max) | max | round),
              noon: (min_by((.hour - 13) | fabs))
            })
          | map({day, date, min, max,
                 icon: (.noon.weather[0].icon | sub("n$"; "d")),
                 desc: .noon.weather[0].description})'
    exit
fi

curl -sf --max-time 10 \
    "https://api.openweathermap.org/data/2.5/weather?APPID=${key}&id=${OPENWEATHER_CITY_ID}&units=${unit}" \
  | jq -c --arg s "$sym" '{desc: .weather[0].description, icon: .weather[0].icon, temp: (.main.temp | round), unit: $s}'
