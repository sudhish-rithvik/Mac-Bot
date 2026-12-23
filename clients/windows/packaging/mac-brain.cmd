@echo off
rem Start the bundled Mac brain on ws://127.0.0.1:8765 (loopback only).
rem Then, in another terminal: mac-windows --text "..." [--private APP]
"%~dp0brain\python\python.exe" -B -m mac_bot.cli serve %*
