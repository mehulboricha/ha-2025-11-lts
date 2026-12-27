# Backport Notes: `webostv` (HA `2026.12.3` -> HA `2025.11.3`)

- **Upstream source:** `home-assistant/core` tag `2026.12.3` (`homeassistant/components/webostv/`)
- **Upstream library pin:** `aiowebostv==2.0.3` (pure Python, `Requires-Python: >=3.12`, dependencies `aiohttp>=3.11` and `wakeonlan>=3.1`)
- **Target runtime:** Stock Home Assistant `2025.11.3` (`ghcr.io/home-assistant/home-assistant:2025.11`, Python `3.13.9`, `linux/arm/v7`)
- **Upstream attribution:** Originally authored and maintained by `@thecode` and Home Assistant Core contributors.

## Why `aiowebostv==2.0.3`?

`2026.12.3` ships `aiowebostv==2.0.3`, which includes the pairing/certificate fix (legacy certificate replaced, WSS port 3001 fallback) as well as:
- `2.0.1`: Fallback to `tv.power` service for screen state
- `2.0.2`: Report TV as off when it announces a shutdown
- `2.0.3`: Raised heartbeat to allow a longer PONG wait

## Core API Shims for HA `2025.11.3`

Every shim in `custom_components/webostv/` is marked with `# HA 2025.11 backport shim:`:

1. **`manifest.json`**:
   - Added `"version": "1.0.0"` (required for custom components / HACS).
   - Set `"documentation"`, `"issue_tracker"`, and `"codeowners"` for this backport repository.
   - Removed post-2025.11 Core-only metadata (`categories`, `connectivity`, `quality_scale`).
2. **`__init__.py`**:
   - `async_setup_entry`: Return `bool` (`True`) as required by HA `2025.11` `ConfigEntry.async_setup`.
   - `async_unload_entry`: Use `hass.config_entries.async_unload_platforms(...)` and return `bool` (`async_unload_platforms_or_raise` was added after `2025.11`).
3. **`config_flow.py`, `device_trigger.py`, `services.py`, `triggers/turn_on.py`**:
   - Added `from __future__ import annotations` in `config_flow.py` for Python 3.13 compatibility with forward-referenced `OptionsFlowHandler` return annotation (PEP 649 deferred annotations are Python 3.14+).
   - Replaced `probatio` (introduced in HA `2026.x`) with `voluptuous as vol` (`vol.Schema`, `vol.Required`, `vol.Optional`, `vol.In`, `vol.All`, `cv.ensure_list`, `cv.has_at_least_one_key`).
   - In `services.py`, used `.value` on `WebOsTvServiceArgument` `StrEnum` keys because `voluptuous` requires `str` rather than `StrEnum` instances.
4. **`coordinator.py`**:
   - Replaced `UpdateFailedUnreachable` (added after `2025.11`) with `UpdateFailed`.
   - Replaced `dr.async_get(...).async_get_or_create_from_info(...)` with `dr.async_get(...).async_get_or_create(config_entry_id=..., **self.device_info)`.
   - Used `TypedDict` key assignment (`device_info["sw_version"] = ...`) instead of attribute assignment, since `DeviceInfo` is a `TypedDict` in HA `2025.11`.
5. **`device_trigger.py`**:
   - Replaced `dr.async_get_device_and_config_entry_for_domain(...)` (added after `2025.11`) with a lookup over `device.config_entries` via `hass.config_entries.async_get_entry(...)`.
6. **`helpers.py`**:
   - Removed `include_child_devices=False` from `device_reg.async_get(device_id)` (kwarg added after `2025.11`).
7. **`media_player.py`**:
   - Replaced `EntityStateAttribute.SUPPORTED_FEATURES` (enum added after `2025.11`) with `ATTR_SUPPORTED_FEATURES`.
8. **`triggers/turn_on.py`**:
   - Removed `TriggerNotTriggeredReporter` and the `did_not_trigger` argument from `TurnOnTrigger.async_attach_runner` (not present in `2025.11`).
   - Inlined legacy top-level `ATTR_DEVICE_ID` / `ATTR_ENTITY_ID` migration into `CONF_OPTIONS` inside `async_validate_complete_config` instead of importing `validate_top_level_schema_fields_in_options` from `homeassistant.helpers.automation`.
9. **`translations/en.json`**:
   - Pre-resolved all `[%key:...%]` macros from `strings.json` so the UI renders clean labels and descriptions without Core's build-time translation compiler.
