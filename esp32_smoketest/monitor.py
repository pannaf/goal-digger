#!/usr/bin/env python3
"""Reset the ESP32 into its app and stream serial. Ctrl-C to quit.

Fixes the 'garbage / nothing' you get from `arduino-cli monitor`, which
doesn't pulse the auto-reset lines. Usage:

    /tmp/esp32venv/bin/python monitor.py [port] [baud]

Needs pyserial:  python3 -m venv venv && venv/bin/pip install pyserial
"""
import sys, time, serial

PORT = sys.argv[1] if len(sys.argv) > 1 else "/dev/cu.usbserial-0001"
BAUD = int(sys.argv[2]) if len(sys.argv) > 2 else 115200

s = serial.Serial(PORT, BAUD, timeout=0.1)
# Hard reset into the application (GPIO0 high = normal boot, pulse EN low->high)
s.setDTR(False)
s.setRTS(True)
time.sleep(0.12)
s.setRTS(False)
s.reset_input_buffer()

print(f"# {PORT} @ {BAUD} — Ctrl-C to exit")
try:
    while True:
        chunk = s.read(512)
        if chunk:
            sys.stdout.write(chunk.decode("utf-8", "replace"))
            sys.stdout.flush()
except KeyboardInterrupt:
    pass
finally:
    s.close()
