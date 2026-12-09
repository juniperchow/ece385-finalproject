#!/usr/bin/env python3
"""Offline demo checks: FFT predictions, one-byte framing, menu, POSIX PTY transport.

A pseudo-terminal verifies bytes and termios setup, not USB electrical timing.
tcdrain is mocked in this PTY test: macOS PTYs can block there even after a read.
"""
import contextlib
import io
import os
import select
import signal
import termios
import threading
import unittest
from unittest.mock import patch

from demo_uart import SerialPort, block, console, expected_peaks, single_u


class FakePort:
    baud = 9600

    def __init__(self):
        self.sent = []

    def set_baud(self, baud):
        self.baud = baud

    def write(self, data):
        self.sent.append((self.baud, data))


class DemoTests(unittest.TestCase):
    def test_frequency_predictions(self):
        self.assertEqual(expected_peaks(), [(2400, 1200, 12, 1172), (9600, 4800, 49, 4785)])

    def test_single_byte_and_stream_block(self):
        port = FakePort()
        single_u(port)
        self.assertEqual(port.sent, [(9600, b"U")])
        for baud, count in ((2400, 60), (9600, 240)):
            port.set_baud(baud)
            block(port)
            self.assertEqual(port.sent[-1], (baud, b"U" * count))

    def test_guided_freeze_stops_before_single_byte(self):
        port = FakePort()
        transcript = io.StringIO()
        with patch("sys.stdin", io.StringIO("d\n\nu\nq\n")), \
             patch("demo_uart.stream_for") as timed, \
             patch("demo_uart.select.select", return_value=([object()], [], [])), \
             contextlib.redirect_stdout(transcript):
            console(port)
        self.assertEqual([call.args[1:] for call in timed.call_args_list], [(2400, 12), (9600, 3)])
        self.assertEqual(port.sent, [(9600, b"U")])
        self.assertIn("FREEZE NOW", transcript.getvalue())
        self.assertIn("SOURCE STOPPED", transcript.getvalue())

    def test_real_posix_transport_and_restore(self):
        def timeout(signum, frame):
            raise TimeoutError("pseudo-terminal transport test exceeded 5 seconds")

        old_handler = signal.signal(signal.SIGALRM, timeout)
        signal.alarm(5)
        master, slave = os.openpty()
        before = termios.tcgetattr(slave)
        port = None
        try:
            port = SerialPort(os.ttyname(slave))
            for baud, speed in ((2400, termios.B2400), (9600, termios.B9600)):
                port.set_baud(baud)
                attrs = termios.tcgetattr(slave)
                self.assertEqual(attrs[4:6], [speed, speed])
                self.assertEqual(attrs[2] & termios.CSIZE, termios.CS8)
                self.assertEqual(attrs[2] & (termios.PARENB | termios.CSTOPB), 0)
            received = []

            def receive():
                if select.select([master], [], [], 2)[0]:
                    received.append(os.read(master, 64))

            reader = threading.Thread(target=receive, daemon=True)
            reader.start()
            with patch("termios.tcdrain") as drain:
                single_u(port)
                drain.assert_called_once_with(port.fd)
            reader.join(timeout=3)
            self.assertEqual(received, [b"U"])
            port.close()
            restored = termios.tcgetattr(slave)
            self.assertEqual(restored[:3], before[:3])
            self.assertEqual(restored[4:], before[4:])
            # Darwin may add a PTY-private local flag on reopen. Check the
            # terminal behavior flags we actually changed, not that kernel flag.
            flags = termios.ECHO | termios.ICANON | termios.ISIG | termios.IEXTEN
            self.assertEqual(restored[3] & flags, before[3] & flags)
        finally:
            if port is not None:
                port.close()
            os.close(slave)
            os.close(master)
            signal.alarm(0)
            signal.signal(signal.SIGALRM, old_handler)


if __name__ == "__main__":
    unittest.main(verbosity=2)
