"""
Full on-demand Windows Network, Wi-Fi Details, Password/Forget, & Cloudflare WARP backend.
Zero background polling when closed: runs netsh wlan & warp-cli off the UI thread ONLY on demand.
"""
from __future__ import annotations

import asyncio
import html
import logging
import os
import re
import socket
import subprocess
import tempfile
import threading
from pathlib import Path
from PySide6.QtCore import Property, QObject, Signal, Slot

log = logging.getLogger("kotone_shell.network")
CREATE_NO_WINDOW = 0x08000000
WARP_CLI = r"C:\Program Files\Cloudflare\Cloudflare WARP\warp-cli.exe"


def _run_hidden(args: list[str], timeout: float = 5.0) -> str:
    try:
        res = subprocess.run(
            args,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
            creationflags=CREATE_NO_WINDOW,
        )
        return (res.stdout or "") + "\n" + (res.stderr or "")
    except Exception:
        return ""


class NetworkBackend(QObject):
    snapshotReady = Signal()
    detailsReady = Signal()
    statusChanged = Signal()
    warpChanged = Signal()
    radiosChanged = Signal()

    def __init__(self) -> None:
        super().__init__()
        self._connected_ssid = ""
        self._signal_pct = 0
        self._ip_addr = ""
        self._radio_type = ""
        self._band_info = ""
        self._networks: list[dict] = []
        self._status_msg = ""
        self._warp_available = os.path.exists(WARP_CLI)
        self._warp_connected = False
        self._warp_status = "Unavailable"
        self._wifi_on = True
        self._bluetooth_on = False
        self._lan_connected = False
        self._lan_name = "Ethernet"
        self._lan_summary = "Cable Unplugged"
        self._selected_details: dict = {}
        self._busy = False

    @Property(str, notify=snapshotReady)
    def connectedSsid(self) -> str:
        return self._connected_ssid

    @Property(int, notify=snapshotReady)
    def signalPct(self) -> int:
        return self._signal_pct

    @Property(str, notify=snapshotReady)
    def ipAddress(self) -> str:
        return self._ip_addr

    @Property(str, notify=snapshotReady)
    def radioType(self) -> str:
        return self._radio_type

    @Property("QVariantList", notify=snapshotReady)
    def networks(self) -> list[dict]:
        return self._networks

    @Property(str, notify=statusChanged)
    def statusMsg(self) -> str:
        return self._status_msg

    @Property(bool, notify=warpChanged)
    def warpAvailable(self) -> bool:
        return self._warp_available

    @Property(bool, notify=warpChanged)
    def warpConnected(self) -> bool:
        return self._warp_connected

    @Property(str, notify=warpChanged)
    def warpStatus(self) -> str:
        return self._warp_status

    @Property(bool, notify=radiosChanged)
    def wifiOn(self) -> bool:
        return self._wifi_on

    @Property(bool, notify=radiosChanged)
    def bluetoothOn(self) -> bool:
        return self._bluetooth_on

    @Property(bool, notify=snapshotReady)
    def lanConnected(self) -> bool:
        return self._lan_connected

    @Property(str, notify=snapshotReady)
    def lanName(self) -> str:
        return self._lan_name

    @Property(str, notify=snapshotReady)
    def lanSummary(self) -> str:
        return self._lan_summary

    @Property("QVariantMap", notify=detailsReady)
    def selectedDetails(self) -> dict:
        return self._selected_details

    def _set_status(self, msg: str) -> None:
        if self._status_msg != msg:
            self._status_msg = msg
            self.statusChanged.emit()

    @Slot()
    def requestScan(self) -> None:
        if self._busy:
            return
        self._busy = True
        self._set_status("Scanning wireless signals...")
        threading.Thread(target=self._scan_worker, daemon=True).start()

    def _query_warp(self) -> None:
        self._warp_available = os.path.exists(WARP_CLI)
        if not self._warp_available:
            self._warp_connected = False
            self._warp_status = "Not Installed"
            self.warpChanged.emit()
            return
        out = _run_hidden([WARP_CLI, "status"], timeout=3.0)
        low = out.lower()
        if "connected" in low and "disconnected" not in low:
            self._warp_connected = True
            self._warp_status = "Connected"
        elif "connecting" in low:
            self._warp_connected = False
            self._warp_status = "Connecting..."
        else:
            self._warp_connected = False
            self._warp_status = "Disconnected"
        self.warpChanged.emit()

    def _query_radios(self) -> None:
        try:
            from winrt.windows.devices.radios import Radio, RadioKind, RadioState

            async def _read():
                await Radio.request_access_async()
                radios = await Radio.get_radios_async()
                w_on = self._wifi_on
                b_on = self._bluetooth_on
                for r in radios:
                    if r.kind == RadioKind.WI_FI:
                        w_on = r.state == RadioState.ON
                    elif r.kind == RadioKind.BLUETOOTH:
                        b_on = r.state == RadioState.ON
                return w_on, b_on

            w_on, b_on = asyncio.run(_read())
            if w_on != self._wifi_on or b_on != self._bluetooth_on:
                self._wifi_on = w_on
                self._bluetooth_on = b_on
                self.radiosChanged.emit()
        except Exception as exc:
            log.debug("WinRT radio query skipped: %s", exc)

    def _set_radio(self, is_wifi: bool, turn_on: bool) -> None:
        def _worker() -> None:
            try:
                from winrt.windows.devices.radios import Radio, RadioKind, RadioState

                async def _apply():
                    await Radio.request_access_async()
                    radios = await Radio.get_radios_async()
                    target_kind = RadioKind.WI_FI if is_wifi else RadioKind.BLUETOOTH
                    target_state = RadioState.ON if turn_on else RadioState.OFF
                    for r in radios:
                        if r.kind == target_kind:
                            await r.set_state_async(target_state)
                            break

                asyncio.run(_apply())
                if is_wifi:
                    self._wifi_on = turn_on
                else:
                    self._bluetooth_on = turn_on
                self.radiosChanged.emit()
                if is_wifi:
                    self._busy = False
                    self.requestScan()
            except Exception as exc:
                log.warning("Radio toggle failed: %s", exc)

        threading.Thread(target=_worker, daemon=True).start()

    @Slot()
    def toggleWifiRadio(self) -> None:
        self._set_radio(True, not self._wifi_on)

    @Slot()
    def toggleBluetoothRadio(self) -> None:
        self._set_radio(False, not self._bluetooth_on)

    def _query_lan(self) -> None:
        """Detect physical wired Ethernet / LAN adapter state, speed, and IPv4 via psutil."""
        try:
            import psutil

            stats = psutil.net_if_stats()
            addrs = psutil.net_if_addrs()
            skip_tokens = (
                "wi-fi", "wifi", "wireless", "wlan", "bluetooth", "loopback",
                "vethernet", "vmware", "virtual", "vbox", "warp", "cloudflare",
                "tailscale", "zerotier", "wintun", "wireguard", "tap-", "tun",
                "pseudo", "teredo", "isatap", "local area connection*",
            )
            best_up = None
            best_down = None
            for name, st in stats.items():
                low = name.lower()
                if any(tok in low for tok in skip_tokens):
                    continue
                if "ethernet" not in low and "lan" not in low and "local area connection" not in low:
                    continue
                ipv4 = ""
                for a in addrs.get(name, []):
                    if a.family == socket.AF_INET and not a.address.startswith("169.254."):
                        ipv4 = a.address
                        break
                if st.isup and ipv4:
                    spd = f"{st.speed} Mbps" if st.speed > 0 else "Connected"
                    best_up = (name, f"{spd} · {ipv4}")
                    break
                elif st.isup:
                    spd = f"{st.speed} Mbps" if st.speed > 0 else "Link Up"
                    best_up = (name, spd)
                elif best_down is None:
                    best_down = (name, "Cable Unplugged")

            if best_up:
                self._lan_connected = True
                self._lan_name = best_up[0]
                self._lan_summary = best_up[1]
            elif best_down:
                self._lan_connected = False
                self._lan_name = best_down[0]
                self._lan_summary = best_down[1]
            else:
                self._lan_connected = False
                self._lan_name = "Ethernet"
                self._lan_summary = "No Wired Adapter"
        except Exception as exc:
            log.debug("LAN query failed: %s", exc)

    def _scan_worker(self) -> None:
        try:
            self._query_radios()
            self._query_warp()
            self._query_lan()

            iface_out = _run_hidden(["netsh", "wlan", "show", "interfaces"])
            cur_ssid = ""
            cur_sig = 0
            radio = ""
            channel = ""
            for line in iface_out.splitlines():
                m_ssid = re.match(r"^\s*SSID\s*:\s*(.+)$", line)
                if m_ssid and "BSSID" not in line:
                    cur_ssid = m_ssid.group(1).strip()
                m_sig = re.match(r"^\s*Signal\s*:\s*(\d+)%", line)
                if m_sig:
                    cur_sig = int(m_sig.group(1))
                m_rad = re.match(r"^\s*Radio type\s*:\s*(.+)$", line)
                if m_rad:
                    radio = m_rad.group(1).strip()
                m_ch = re.match(r"^\s*Channel\s*:\s*(\d+)", line)
                if m_ch:
                    ch_n = int(m_ch.group(1))
                    channel = "5 GHz" if ch_n >= 36 else "2.4 GHz"

            ip = "Offline"
            try:
                s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                s.settimeout(0.4)
                s.connect(("8.8.8.8", 80))
                ip = s.getsockname()[0]
                s.close()
            except Exception:
                pass

            prof_out = _run_hidden(["netsh", "wlan", "show", "profiles"])
            saved_profiles: set[str] = set()
            for line in prof_out.splitlines():
                m_p = re.search(r":\s*(.+)$", line)
                if m_p and ("All User Profile" in line or "Profil" in line):
                    saved_profiles.add(m_p.group(1).strip())

            net_out = _run_hidden(["netsh", "wlan", "show", "networks", "mode=bssid"])
            nets_map: dict[str, dict] = {}
            cur_name = ""
            for line in net_out.splitlines():
                m_n = re.match(r"^\s*SSID\s+\d+\s*:\s*(.*)$", line)
                if m_n:
                    cur_name = m_n.group(1).strip()
                    if cur_name and cur_name not in nets_map:
                        nets_map[cur_name] = {
                            "ssid": cur_name,
                            "signal": 0,
                            "auth": "WPA2-Personal",
                            "secured": True,
                            "saved": cur_name in saved_profiles,
                            "connected": cur_name == cur_ssid,
                        }
                    continue
                if not cur_name:
                    continue
                m_a = re.match(r"^\s*Authentication\s*:\s*(.+)$", line)
                if m_a:
                    auth_txt = m_a.group(1).strip()
                    nets_map[cur_name]["auth"] = auth_txt
                    nets_map[cur_name]["secured"] = "open" not in auth_txt.lower()
                m_s = re.match(r"^\s*Signal\s*:\s*(\d+)%", line)
                if m_s:
                    sig = int(m_s.group(1))
                    if sig > nets_map[cur_name]["signal"]:
                        nets_map[cur_name]["signal"] = sig

            nets = sorted(
                nets_map.values(),
                key=lambda x: (not x["connected"], not x["saved"], -x["signal"]),
            )

            self._connected_ssid = cur_ssid
            self._signal_pct = cur_sig
            self._ip_addr = ip
            self._radio_type = f"{radio} · {channel}".strip(" ·")
            self._networks = nets[:12]
            self._set_status("" if cur_ssid else "Not connected to Wi-Fi")
            self.snapshotReady.emit()

            if nets:
                self._load_details_sync(nets[0]["ssid"])
        except Exception as exc:
            log.warning("Network scan failed: %s", exc)
            self._set_status("Scan failed")
        finally:
            self._busy = False

    @Slot(str)
    def requestDetails(self, ssid: str) -> None:
        if not ssid:
            return
        threading.Thread(target=self._load_details_sync, args=(ssid,), daemon=True).start()

    def _load_details_sync(self, ssid: str) -> None:
        entry = next((n for n in self._networks if n["ssid"] == ssid), None)
        is_conn = bool(entry and entry["connected"]) or (ssid == self._connected_ssid)
        is_saved = bool(entry and entry["saved"])
        auth = entry["auth"] if entry else "WPA2-Personal"
        signal = entry["signal"] if entry else (self._signal_pct if is_conn else 0)
        password = ""

        if is_saved or is_conn:
            out = _run_hidden(["netsh", "wlan", "show", "profile", f"name={ssid}", "key=clear"])
            for line in out.splitlines():
                m_k = re.match(r"^\s*Key Content\s*:\s*(.+)$", line)
                if m_k:
                    password = m_k.group(1).strip()
                    break

        self._selected_details = {
            "ssid": ssid,
            "connected": is_conn,
            "saved": is_saved,
            "signal": signal,
            "auth": auth,
            "ip": self._ip_addr if is_conn else "—",
            "radio": self._radio_type if is_conn else "—",
            "password": password,
        }
        self.detailsReady.emit()

    @Slot()
    def toggleWarp(self) -> None:
        if not self._warp_available:
            return
        target_cmd = "disconnect" if self._warp_connected else "connect"
        self._warp_status = "Disconnecting..." if self._warp_connected else "Connecting..."
        self.warpChanged.emit()

        def _do_warp() -> None:
            _run_hidden([WARP_CLI, target_cmd], timeout=6.0)
            self._query_warp()
            # Refresh IP since WARP changes route IP
            self._busy = False
            self.requestScan()

        threading.Thread(target=_do_warp, daemon=True).start()

    @Slot(str, str)
    def connectWifi(self, ssid: str, password: str = "") -> None:
        if not ssid:
            return
        self._set_status(f"Connecting to {ssid}...")

        def _conn() -> None:
            if password:
                # Create native Windows WPA2-Personal XML profile & add it cleanly
                safe_ssid = html.escape(ssid)
                safe_pw = html.escape(password)
                hex_ssid = ssid.encode("utf-8").hex().upper()
                xml = f"""<?xml version="1.0"?>
<WLANProfile xmlns="http://www.microsoft.com/networking/WLAN/profile/v1">
  <name>{safe_ssid}</name>
  <SSIDConfig><SSID><hex>{hex_ssid}</hex><name>{safe_ssid}</name></SSID></SSIDConfig>
  <connectionType>ESS</connectionType>
  <connectionMode>auto</connectionMode>
  <MSM><security>
    <authEncryption><authentication>WPA2PSK</authentication><encryption>AES</encryption><useOneX>false</useOneX></authEncryption>
    <sharedKey><keyType>passPhrase</keyType><protected>false</protected><keyMaterial>{safe_pw}</keyMaterial></sharedKey>
  </security></MSM>
</WLANProfile>"""
                tmp_path = None
                try:
                    with tempfile.NamedTemporaryFile("w", suffix=".xml", delete=False, encoding="utf-8") as tf:
                        tf.write(xml)
                        tmp_path = tf.name
                    _run_hidden(["netsh", "wlan", "add", "profile", f"filename={tmp_path}", "user=all"])
                finally:
                    if tmp_path and os.path.exists(tmp_path):
                        try:
                            os.remove(tmp_path)
                        except Exception:
                            pass

            out = _run_hidden(["netsh", "wlan", "connect", f"name={ssid}", f"ssid={ssid}"])
            if "successfully" in out.lower() or "berhasil" in out.lower():
                self._set_status(f"Connected to {ssid}!")
            else:
                self._set_status("Check password or try again")
            self._busy = False
            self.requestScan()

        threading.Thread(target=_conn, daemon=True).start()

    @Slot()
    def disconnectWifi(self) -> None:
        self._set_status("Disconnecting Wi-Fi...")

        def _disc() -> None:
            _run_hidden(["netsh", "wlan", "disconnect"])
            self._busy = False
            self.requestScan()

        threading.Thread(target=_disc, daemon=True).start()

    @Slot(str)
    def forgetWifi(self, ssid: str) -> None:
        if not ssid:
            return
        self._set_status(f"Forgetting {ssid}...")

        def _forget() -> None:
            _run_hidden(["netsh", "wlan", "delete", "profile", f"name={ssid}"])
            self._busy = False
            self.requestScan()

        threading.Thread(target=_forget, daemon=True).start()

    @Slot(str)
    def openWindowsSettings(self, uri: str) -> None:
        def _launch() -> None:
            try:
                os.startfile(uri)
            except Exception:
                pass

        threading.Thread(target=_launch, daemon=True).start()
