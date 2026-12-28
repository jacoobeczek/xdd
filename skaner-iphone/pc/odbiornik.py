"""Odbiera kody z telefonu i wpisuje je jak klawiatura, z Enterem."""
import secrets, socket, socketserver
from pathlib import Path
import time
from pynput.keyboard import Controller, Key, KeyCode

PORT = 8765
pin_file = Path.home() / ".skaner_pin"
if not pin_file.exists():
    pin_file.write_text(f"{secrets.randbelow(1000000):06d}")
PIN = pin_file.read_text().strip()
keyboard = Controller()

class Handler(socketserver.StreamRequestHandler):
    timeout = 5

    def handle(self):
        try:
            text = self.rfile.readline(256).decode("utf-8").rstrip("\n")
        except (OSError, UnicodeDecodeError):
            return
        pin, _, code = text.partition("\t")
        if pin != PIN or not code or len(code) > 128 or not code.isprintable():
            self.wfile.write(b"NO")
            return
        # Cyfry jako zwykłe klawisze (Windows), żeby przechodziły przez AnyDesk
        for ch in code:
            if ch in "0123456789":
                key = KeyCode.from_vk(0x30 + int(ch))
                keyboard.press(key)
                keyboard.release(key)
            else:
                keyboard.type(ch)
            time.sleep(0.02)
        time.sleep(0.05)
        keyboard.press(Key.enter)
        keyboard.release(Key.enter)
        self.wfile.write(b"OK")
        print("Wpisano:", code)

def local_ip():
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
        try:
            s.connect(("10.255.255.255", 1))
            return s.getsockname()[0]
        except OSError:
            return "sprawdź przez ipconfig"

print(f"IP komputera: {local_ip()}\nPIN: {PIN}\nZostaw to okno otwarte.")
socketserver.TCPServer(("0.0.0.0", PORT), Handler).serve_forever()
