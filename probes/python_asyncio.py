#!/usr/bin/env python3
import asyncio, sys

async def main():
    host = sys.argv[1]
    port = int(sys.argv[2])
    reader, writer = await asyncio.wait_for(
        asyncio.open_connection(
            host, port,
            happy_eyeballs_delay=0.25,
            interleave=1,
        ),
        timeout=10,
    )
    peer = writer.get_extra_info('peername')
    print(peer[0])
    writer.close()
    await writer.wait_closed()

asyncio.run(main())
