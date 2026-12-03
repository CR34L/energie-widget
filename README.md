# Energie

A macOS desktop widget for your home's power flows: grid import or export,
solar production, battery charge and discharge, and house consumption. It also
shows the battery state of charge and the current electricity price.

The widget reads a small JSON document from your own server on the local
network. That can be anything that speaks HTTP: a Home Assistant bridge (an
example is included), a script next to your inverter, or an existing home
energy stack.

- **Sizes:** small (four rows) and medium (four tiles plus the price).
- **Refresh:** 1 s, 2 s, 5 s, 10 s or 30 s, chosen per widget under *Edit Widget*.
- **Menu bar agent:** a small background app. It fetches the values, stores
  them for the widget, shows the house load in the menu bar, and starts at
  login.
- **Languages:** German or English, following the system language.
- **No secrets on the Mac:** the endpoint needs no token.

## How it works

```
your server  ──HTTP──▶  Energie.app (menu bar agent)  ──app group──▶  widget
   /now JSON              polls at the chosen interval                 redraws
```

macOS limits how often a desktop widget redraws. The agent asks for a reload
every time it fetches, but the system may coalesce reloads. The time in the
widget's corner shows how fresh the values are.

## The `/now` JSON

All power values are in watts. Any value may be `null`.

```json
{
  "time": 1796298558,
  "grid_import_w": 123,
  "grid_export_w": 0,
  "grid_source": "tibber",
  "pv_w": 418,
  "battery_w": 1008,
  "house_w": 1341,
  "soc": 87,
  "price": 0.3159
}
```

| Field | Meaning |
|---|---|
| `time` | Unix time of the reading |
| `grid_import_w` / `grid_export_w` | From the grid / into the grid, both ≥ 0 |
| `pv_w` | Solar production |
| `battery_w` | **Positive = discharging**, negative = charging |
| `house_w` | Total house consumption |
| `soc` | Battery state of charge, % |
| `price` | Current electricity price, EUR/kWh |
| `grid_source` | Free text describing where the grid value came from (optional) |

### Example: Home Assistant

`examples/ha_now_server.py` serves `/now` from Home Assistant sensor states. It
uses the Python standard library only:

```sh
export HA_URL=http://homeassistant.local:8123
export HA_TOKEN=...                       # long-lived access token
export GRID_IMPORT=sensor.grid_import_power
export GRID_EXPORT=sensor.grid_export_power
export PV=sensor.pv_power
export HOUSE=sensor.house_power
python3 examples/ha_now_server.py --port 5080
```

If you don't set a battery sensor, the server derives battery power as house
minus solar minus net grid.

## Build

Requirements: macOS 14 or later, Xcode 15 or later, and
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

1. Copy `Local.xcconfig.example` to `Local.xcconfig` and set:
   - your Apple developer team ID, which is needed for the app group the app
     and the widget share;
   - the signing identity;
   - optionally, a default endpoint URL.
2. Run `./build.sh`. It builds a universal app, installs it to
   `~/Applications/Energie.app` and starts it.
3. If macOS (or a firewall such as LuLu) asks about local network access,
   allow it.
4. Right-click the desktop, choose **Edit Widgets…**, search for **Energie**
   and drag it onto the desktop. Right-click it and choose **Edit "Energie"**
   to pick the refresh interval.

You can also set or change the endpoint later from the menu bar icon
(**Endpoint…**).

## License

MIT, see [LICENSE](LICENSE).
