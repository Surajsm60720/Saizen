"""Loopback HTTPS proxy that adds delay, limits bandwidth and drops connections.

usage: slow_proxy.py PORT_FILE DELAY_MS KBIT_PER_S DROP_PERCENT
It tunnels encrypted bytes and never sees or logs what is inside them.
"""
import asyncio
import random
import sys
from pathlib import Path

port_file, delay, rate, drop = sys.argv[1], float(sys.argv[2]) / 1000, float(sys.argv[3]) * 125, float(sys.argv[4])


class Link:
    """One shared pipe, like a phone's radio: every connection competes for it."""

    def __init__(self):
        self.free_at = 0.0

    async def send(self, size):
        now = asyncio.get_running_loop().time()
        self.free_at = max(now, self.free_at) + size / rate
        await asyncio.sleep(self.free_at - now + delay / 2)


down, up = Link(), Link()


async def pump(reader, writer, link):
    try:
        while data := await reader.read(4096):
            await link.send(len(data))
            writer.write(data)
            await writer.drain()
    except (OSError, asyncio.IncompleteReadError):
        pass
    finally:
        writer.close()


async def handle(reader, writer):
    try:
        line = (await reader.readuntil(b"\r\n\r\n")).split(b"\r\n")[0].decode()
        method, target, _ = line.split(" ")
        if method != "CONNECT" or random.random() * 100 < drop:
            writer.close()
            return
        host, port = target.rsplit(":", 1)
        await asyncio.sleep(delay)
        remote_reader, remote_writer = await asyncio.open_connection(host, int(port))
        writer.write(b"HTTP/1.1 200 OK\r\n\r\n")
        await asyncio.gather(pump(reader, remote_writer, up), pump(remote_reader, writer, down))
    except (OSError, ValueError, asyncio.IncompleteReadError):
        writer.close()


async def main():
    server = await asyncio.start_server(handle, "127.0.0.1", 0)
    Path(port_file).write_text(str(server.sockets[0].getsockname()[1]))
    async with server:
        await server.serve_forever()


asyncio.run(main())
