"""Async SA-MP UDP status query helper."""

import asyncio
import socket
from typing import Any


def _query_samp_sync(host: str, port: int, timeout: float = 2.0) -> dict[str, Any]:
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.settimeout(timeout)
    try:
        octets = bytes(int(x) for x in socket.gethostbyname(host).split("."))
        packet = b"SAMP" + octets + port.to_bytes(2, "little") + b"i"
        sock.sendto(packet, (host, port))
        data, _ = sock.recvfrom(2048)
        if len(data) < 16 or data[:4] != b"SAMP":
            return {"online": False}

        offset = 11
        password = bool(data[offset])
        offset += 1
        players = int.from_bytes(data[offset : offset + 2], "little")
        offset += 2
        maxplayers = int.from_bytes(data[offset : offset + 2], "little")
        offset += 2

        hn_len = int.from_bytes(data[offset : offset + 4], "little")
        offset += 4
        hostname = data[offset : offset + hn_len].decode("latin1", errors="replace")
        offset += hn_len

        gm_len = int.from_bytes(data[offset : offset + 4], "little")
        offset += 4
        gamemode = data[offset : offset + gm_len].decode("latin1", errors="replace")
        offset += gm_len

        map_len = int.from_bytes(data[offset : offset + 4], "little")
        offset += 4
        mapname = data[offset : offset + map_len].decode("latin1", errors="replace")

        return {
            "online": True,
            "password": password,
            "players": players,
            "maxplayers": maxplayers,
            "hostname": hostname,
            "gamemode": gamemode,
            "mapname": mapname,
        }
    except Exception:
        return {"online": False}
    finally:
        sock.close()


async def query_samp_server(host: str, port: int, timeout: float = 2.0) -> dict[str, Any]:
    """Query a SA-MP server asynchronously via UDP."""
    return await asyncio.to_thread(_query_samp_sync, host, port, timeout)
