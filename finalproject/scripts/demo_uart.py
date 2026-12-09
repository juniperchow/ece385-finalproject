#!/usr/bin/env python3
"""Interactive demo source for the external UART TX wired to F14.

Linux/macOS, Python 3 standard library only. This sends stimulus, not board
commands. Board switches still control acquisition. No UART receive/decoder is
assumed in the FPGA. Use --dry-run to rehearse without opening a serial device.
"""
import argparse
import glob
import os
import select
import sys
import time


class SerialPort:
    def __init__(self, path):
        import termios
        import tty
        self.termios = termios
        self.fd = os.open(path, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
        self.saved = None
        try:
            self.saved = termios.tcgetattr(self.fd)
            tty.setraw(self.fd, termios.TCSANOW)
            self.set_baud(9600)
        except BaseException:
            self.close()
            raise

    def set_baud(self, baud):
        t = self.termios
        attrs = t.tcgetattr(self.fd)
        attrs[0] = 0  # No software flow control or input transformations.
        attrs[1] = 0  # No output transformations (especially newline insertion).
        attrs[2] &= ~(t.CSIZE | t.PARENB | t.CSTOPB | getattr(t, "CRTSCTS", 0))
        attrs[2] |= t.CS8 | t.CREAD | t.CLOCAL
        attrs[3] = 0
        attrs[4] = attrs[5] = {2400: t.B2400, 9600: t.B9600}[baud]
        t.tcsetattr(self.fd, t.TCSADRAIN, attrs)
        self.baud = baud

    def write(self, data):
        pending = memoryview(data)
        deadline = time.monotonic() + 5
        while pending:
            remaining = deadline - time.monotonic()
            if remaining <= 0 or not select.select([], [self.fd], [], remaining)[1]:
                raise TimeoutError("UART write timed out; check adapter/port ownership")
            try:
                count = os.write(self.fd, pending)
            except BlockingIOError:
                continue
            if count == 0:
                raise OSError("UART write returned zero bytes")
            pending = pending[count:]
        # Bound queued stimulus to one short block, so Stop/Single-byte commands
        # don't sit behind seconds of old data. USB/host gaps may remain between blocks.
        self.termios.tcdrain(self.fd)

    def close(self):
        if self.fd is not None:
            try:
                if self.saved is not None:
                    self.termios.tcsetattr(self.fd, self.termios.TCSANOW, self.saved)
            finally:
                os.close(self.fd)
                self.fd = None


class DryPort:
    baud = 9600

    def set_baud(self, baud):
        self.baud = baud

    def write(self, data):
        time.sleep(len(data) * 10 / self.baud)

    def close(self):
        pass


def block(port):
    """Quarter-second block: hardware UART controls bit timing, never Python sleeps."""
    port.write(b"U" * (port.baud // 40))  # Ten serial bits per 8N1 character.


def stream_for(port, baud, seconds):
    port.set_baud(baud)
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        block(port)


def single_u(port):
    port.set_baud(9600)
    port.write(b"U")  # Exactly one byte, no CR/LF and no keyboard repeat.


def expected_peaks():
    """Check ideal gap-free repeated-U signals against the repo's integer FFT."""
    from dsp_model import fixed
    rows = []
    for baud, expected_bin in ((2400, 12), (9600, 49)):
        for phase in range(8):
            # Repeated U = start 0, data 10101010 (LSB first), stop 1.
            # Integer arithmetic samples eight different phases of that square wave.
            samples = [16384 if ((n * baud * 8 + phase * 100000) // 800000) % 2
                       else -16384 for n in range(1024)]
            bins = fixed(samples)
            peak = max(range(1, 513), key=lambda k: bins[k][0] ** 2 + bins[k][1] ** 2)
            if peak != expected_bin:
                raise AssertionError((baud, phase, peak, expected_bin))
        rows.append((baud, baud // 2, expected_bin, (expected_bin * 100000 + 512) // 1024))
    return rows


HELP = """
Type a letter then Enter. The FPGA switches control LIVE/PLAY/ARM/TRIG.
  l  continuous LOW tone:  U at 2400 baud -> nominal 1200 Hz; PEAK about 1172
  h  continuous HIGH tone: U at 9600 baud -> nominal 4800 Hz; PEAK about 4785
  s  stop transmitting; TX returns idle high
  u  send exactly ONE U at 9600 baud (wait for ARMF/ARMR on the board first)
  d  DDR showcase: 12 seconds LOW, 3 seconds HIGH, then cue manual freeze
  ?  show controls
  q  stop and quit
"""


def console(port):
    print(HELP, flush=True)
    streaming = False
    awaiting_freeze = False
    while True:
        if streaming and not select.select([sys.stdin], [], [], 0)[0]:
            block(port)
            continue
        line = sys.stdin.readline()
        if not line:
            break
        command = line.strip().lower()
        if awaiting_freeze and command == "":
            streaming = False
            awaiting_freeze = False
            print("SOURCE STOPPED. Keep SW0=1. Compare VIEW 0000 (LOW) and 1023 (HIGH).", flush=True)
        elif command in ("l", "h"):
            port.set_baud(2400 if command == "l" else 9600)
            streaming = True
            awaiting_freeze = False
            print(f"Streaming U at {port.baud} baud. Let the display settle for 1 second.", flush=True)
        elif command == "s":
            streaming = False
            awaiting_freeze = False
            print("STOPPED: idle high. Capture source is no longer changing.", flush=True)
        elif command == "u":
            streaming = False
            awaiting_freeze = False
            single_u(port)
            print("Sent ONE U at 9600 8N1. Expect TRIG and +1024 samples if previously armed.", flush=True)
        elif command == "d":
            print("Board must be LIVE: SW0=0, SW11=0. Recording LOW for 12 seconds...", flush=True)
            stream_for(port, 2400, 12)
            print("Recording HIGH for 3 seconds...", flush=True)
            stream_for(port, 9600, 3)
            print("FREEZE NOW: raise SW0 within 5 seconds; wait for PLAY, then press Enter here.\n"
                  "HIGH continues until you confirm. Do not press reset.", flush=True)
            streaming = True
            awaiting_freeze = True
        elif command == "q":
            break
        elif command == "?":
            print(HELP, flush=True)
        else:
            print("Use l/h/s/u/d/?/q, then Enter.", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", help="External adapter device, e.g. /dev/ttyUSB0 or /dev/cu.usbserial-...")
    parser.add_argument("--list", action="store_true", help="List candidate devices; no port is opened")
    parser.add_argument("--dry-run", action="store_true", help="Rehearse menu and timed cues without hardware")
    parser.add_argument("--check", action="store_true", help="Check expected tone peaks with the Python FFT model")
    args = parser.parse_args()
    if args.list:
        paths = sorted({p for pattern in ("/dev/serial/by-id/*", "/dev/ttyUSB*", "/dev/ttyACM*",
                                         "/dev/cu.usb*", "/dev/cu.SLAB*") for p in glob.glob(pattern)})
        print("\n".join(paths) or "No matching adapter found. Check connection and driver.")
        print("Select the adapter whose TX is wired to F14; the board programming port may also appear.")
        return
    if args.check:
        for baud, hz, bin_number, shown in expected_peaks():
            print(f"PASS ideal repeated U: baud={baud}, tone={hz} Hz, bin={bin_number}, PEAK={shown} Hz")
        print("USB/host gaps and adapter clock tolerance can perturb real captures; rehearse both tones.")
        return
    if args.port and args.dry_run:
        parser.error("choose --port or --dry-run")
    if not args.port and not args.dry_run:
        parser.error("use --list, then --port DEVICE; or --dry-run to rehearse")
    port = None
    try:
        port = DryPort() if args.dry_run else SerialPort(args.port)
        print("DRY RUN: no serial device opened." if args.dry_run else
              f"Opened {args.port} at 9600 8N1. Close other terminal programs using this adapter.")
        console(port)
    except (KeyboardInterrupt, EOFError):
        print("\nStopped.")
    except (OSError, TimeoutError) as error:
        parser.exit(1, f"Serial error: {error}\nCheck device path, access permissions, and competing terminal programs.\n")
    finally:
        if port is not None:
            port.close()


if __name__ == "__main__":
    main()
