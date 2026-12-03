#!/usr/bin/env python3
"""Minimal /now server for the Energie widget, backed by Home Assistant.

Reads a few sensor states from the Home Assistant REST API and serves them as
the JSON the widget expects. Standard library only.

    export HA_URL=http://homeassistant.local:8123
    export HA_TOKEN=...            # long-lived access token
    export GRID_IMPORT=sensor.grid_import_power
    export GRID_EXPORT=sensor.grid_export_power   # optional
    export PV=sensor.pv_power
    export HOUSE=sensor.house_power
    export BATTERY=sensor.battery_power           # optional, + = discharging
    export SOC=sensor.battery_soc                 # optional
    export PRICE=sensor.electricity_price         # optional, EUR/kWh
    # optional "today" / "month" blocks (leave unset to opt out):
    export TODAY_GRID=... TODAY_BATTERY=... TODAY_PV=... TODAY_HOUSE=...   # kWh
    export TODAY_COST=... TODAY_LOSS=... MONTH_GRID=... MONTH_COST=...      # EUR / kWh
    python3 ha_now_server.py --port 5080

Without BATTERY, battery power is derived as house - pv - (import - export).
"""

import argparse
import json
import os
import time
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def state(entity):
    if not entity:
        return None
    request = urllib.request.Request(
        f"{os.environ['HA_URL'].rstrip('/')}/api/states/{entity}",
        headers={"Authorization": f"Bearer {os.environ['HA_TOKEN']}"})
    try:
        with urllib.request.urlopen(request, timeout=3) as response:
            return float(json.load(response)["state"])
    except (OSError, KeyError, ValueError):
        return None


def snapshot():
    env = os.environ.get
    grid_in, grid_out = state(env("GRID_IMPORT")), state(env("GRID_EXPORT")) or 0.0
    pv, house = state(env("PV")), state(env("HOUSE"))
    battery = state(env("BATTERY"))
    if battery is None and None not in (grid_in, pv, house):
        battery = house - pv - (grid_in - grid_out)
    out = {"time": int(time.time()), "grid_import_w": grid_in, "grid_export_w": grid_out,
           "grid_source": "home-assistant", "pv_w": pv, "battery_w": battery,
           "house_w": house, "soc": state(env("SOC")), "price": state(env("PRICE"))}
    today = {key: state(env(var)) for key, var in (
        ("grid_kwh", "TODAY_GRID"), ("battery_kwh", "TODAY_BATTERY"), ("pv_kwh", "TODAY_PV"),
        ("house_kwh", "TODAY_HOUSE"), ("grid_cost_eur", "TODAY_COST"),
        ("loss_kwh", "TODAY_LOSS")) if env(var)}
    month = {key: state(env(var)) for key, var in (
        ("grid_kwh", "MONTH_GRID"), ("grid_cost_eur", "MONTH_COST")) if env(var)}
    if today:
        out["today"] = today
    if month:
        out["month"] = month
    return out


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.rstrip("/") != "/now":
            self.send_error(404)
            return
        body = json.dumps(snapshot()).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--host", default="0.0.0.0")
    parser.add_argument("--port", type=int, default=5080)
    args = parser.parse_args()
    ThreadingHTTPServer((args.host, args.port), Handler).serve_forever()
