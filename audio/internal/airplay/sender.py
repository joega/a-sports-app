"""Private pyatv bridge. Commands and audio arrive on stdin, never in argv."""
import asyncio
import ipaddress
import json
import logging
import sys
from importlib.metadata import version

logging.disable(logging.CRITICAL)


def reply(status, **fields):
    print(json.dumps(dict(status=status, **fields)), flush=True)


try:
    if version("pyatv") != "0.18.0":
        raise ImportError
    import pyatv
    from pyatv import conf, exceptions
    from pyatv.const import Protocol, PairingRequirement
    from pyatv.protocols.airplay.auth import extract_credentials
    from pyatv.protocols.airplay.utils import (
        AirPlayMajorVersion, get_pairing_requirement, get_protocol_version,
        is_password_required,
    )
    from pyatv.protocols.raop.protocols import StreamContext, airplayv1, airplayv2
    from pyatv.protocols.raop.stream_client import StreamClient
    from pyatv.settings import Settings
    from pyatv.support.http import http_connect
    from pyatv.support.rtsp import RtspSession
except Exception:
    reply("missing")
    sys.exit(1)


async def prepare(config, service, force):
    if service.credentials or (not force and
            get_pairing_requirement(service) != PairingRequirement.Mandatory):
        reply("ready")
        return
    pairing = await pyatv.pair(config, Protocol.RAOP, asyncio.get_running_loop(),
                               name="A Sports App")
    try:
        await pairing.begin()
        reply("pin")
        code = sys.stdin.buffer.readline(6).strip()
        if len(code) != 4 or not code.isdigit():
            return
        pairing.pin(int(code))
        await pairing.finish()
        if not pairing.has_paired or not pairing.service.credentials:
            raise exceptions.PairingError()
        reply("paired", credentials=pairing.service.credentials)
    finally:
        await pairing.close()


class LivePCM:
    """Start the mix only once the receiver has accepted RECORD and FLUSH."""
    duration = 0

    def __init__(self, connection):
        self.connection = connection
        self.started = False

    async def readframes(self, count):
        if not self.started:
            self.started = True
            reply("playing")
        if not self.connection.transport or self.connection.transport.is_closing():
            raise ConnectionError
        packet = await asyncio.to_thread(sys.stdin.buffer.read, count * 4)
        if len(packet) != count * 4:
            # End immediately, without padding a live radio session with silence.
            raise EOFError
        return packet


async def play(config, service):
    # pyatv's high-level file player can set a default receiver volume.
    # Use the pinned low-level PCM API to leave hardware volume untouched.
    settings = Settings()
    connection = await http_connect(str(config.address), service.port)
    try:
        rtsp = RtspSession(connection)
        context = StreamContext()
        context.credentials = extract_credentials(service)
        major = get_protocol_version(service, settings.protocols.raop.protocol_version)
        protocol = (airplayv2.AirPlayV2 if major == AirPlayMajorVersion.AirPlayV2
                    else airplayv1.AirPlayV1)
        client = StreamClient(rtsp, context, protocol(context, rtsp), settings)
        try:
            await client.initialize(service.properties)
            await client.send_audio(LivePCM(connection))
        finally:
            client.close()
    finally:
        connection.close()


async def run():
    req = json.loads(sys.stdin.buffer.readline(8192))
    props = json.loads(req["info"] or "{}")
    config = conf.AppleTV(ipaddress.IPv4Address(req["address"]), "AirPlay")
    service = conf.ManualService(req["id"], Protocol.RAOP, req["port"], props,
                                 credentials=req["credentials"] or None)
    config.add_service(service)
    if props.get("acl") == "1" or props.get("act") == "2" or is_password_required(service):
        reply("restricted")
        return
    if any(props.get(k, v) != v for k, v in (("sr", "44100"), ("ss", "16"), ("ch", "2"))):
        reply("format")
        return
    if req["mode"] == "prepare":
        await prepare(config, service, req["force"])
    elif req["mode"] == "play":
        await play(config, service)


try:
    asyncio.run(run())
except (exceptions.PairingError, exceptions.AuthenticationError):
    reply("auth")
except Exception:
    reply("failed")
