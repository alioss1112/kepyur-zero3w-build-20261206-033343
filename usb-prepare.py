#!/usr/bin/python3
"""Claim only the known Kepyur adapters; request SuperSpeed on cold plug."""
from pathlib import Path
import subprocess, time, sys
IDS={('2357','0115'),('2357','012d'),('2357','0138'),('0bda','b812')}
def read(p): return p.read_text().strip()
def find():
    for p in sorted(Path('/sys/bus/usb/devices').glob('*')):
        try:
            if (read(p/'idVendor'),read(p/'idProduct')) in IDS: return p
        except OSError: pass
    return None
def unbind(p):
    for interface in p.glob(p.name+':*'):
        driver=interface/'driver'
        if driver.is_symlink():
            try: (driver/'unbind').write_text(interface.name)
            except OSError as e: print(e, file=sys.stderr)
for _ in range(20):
    p=find()
    if p: break
    time.sleep(.5)
if not p: sys.exit('No supported RTL8812BU found; reconnect adapter')
unbind(p)
if float(read(p/'speed'))<5000:
    bus,port=p.name.split('-',1)
    subprocess.run(['/usr/local/bin/wsdr_usbmode','--bus',bus,'--port',port,'--to','3','--pid','0x'+read(p/'idProduct')],check=True)
    for _ in range(20):
        time.sleep(.5);p=find()
        if p and float(read(p/'speed'))>=5000: break
    else: sys.exit('Adapter did not enumerate at SuperSpeed; check USB3 host/cable')
    unbind(p)
