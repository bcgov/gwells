"""Forward the debug port to debugpy, but only for clients that send something.

debugpy's adapter stops accepting clients after a connection that closes without
sending a byte (a port check, a health probe), so those are dropped here.
Usage: python3 debugpy_gate.py LISTEN_PORT DEBUGPY_PORT
"""
import asyncio
import sys


async def pipe(reader, writer):
    try:
        while data := await reader.read(65536):
            writer.write(data)
            await writer.drain()
    except OSError:
        pass
    finally:
        writer.close()


async def handle(reader, writer, target):
    first = await reader.read(65536)
    if not first:
        writer.close()
        return
    try:
        up_reader, up_writer = await asyncio.open_connection("127.0.0.1", target)
    except OSError:
        writer.close()
        return
    up_writer.write(first)
    await asyncio.gather(pipe(reader, up_writer), pipe(up_reader, writer))


async def main(listen, target):
    server = await asyncio.start_server(lambda r, w: handle(r, w, target), "0.0.0.0", listen)
    async with server:
        await server.serve_forever()


asyncio.run(main(int(sys.argv[1]), int(sys.argv[2])))
