#!/usr/bin/env python3
"""A stand-in for Hyprland's two sockets, for tests/service.test.sh, so
Quickshell's own Hyprland integration (raw events, `activeToplevel`,
`refreshToplevels`) runs the way it does in the shell.

- `.socket2.sock` (events): every line appended to STATE_DIR/events is sent
  to each connected listener (`configreloaded>>`, `activewindowv2>>abc`...).
- `.socket.sock` (requests): `j/clients` answers STATE_DIR/clients.json
  (a JSON list, `[]` if missing); other `j/` requests answer `[]` or `{}`;
  anything else answers `ok`. Requests are appended to hyprland-requests.txt.

Usage: python3 -I fake-hyprland.py SOCKET_DIR STATE_DIR
"""
import os
import socket
import sys
import threading
import time

sockdir, state = sys.argv[1], sys.argv[2]
listeners = []
lock = threading.Lock()


def read(name, default):
    try:
        with open(os.path.join(state, name)) as f:
            return f.read()
    except OSError:
        return default


def serve_requests():
    path = os.path.join(sockdir, ".socket.sock")
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(path)
    server.listen(16)
    while True:
        conn, _ = server.accept()
        try:
            conn.settimeout(2)
            request = conn.recv(4096).decode(errors="replace").strip()
            with lock, open(os.path.join(state, "hyprland-requests.txt"), "a") as log:
                log.write(request + "\n")
            command = request.split("/", 1)[-1] if request.startswith("j/") else request
            if request.startswith("j/") and command.startswith("clients"):
                reply = read("clients.json", "[]")
            elif request.startswith("j/") and command.startswith(("monitors", "workspaces")):
                reply = "[]"
            elif request.startswith("j/"):
                reply = "{}"
            else:
                reply = "ok"
            conn.sendall(reply.encode())
        except OSError:
            pass
        finally:
            conn.close()


def serve_events():
    path = os.path.join(sockdir, ".socket2.sock")
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    server.bind(path)
    server.listen(16)
    while True:
        conn, _ = server.accept()
        with lock:
            listeners.append(conn)


def pump_events():
    sent = 0
    events = os.path.join(state, "events")
    while True:
        try:
            with open(events) as f:
                lines = f.read().splitlines()
        except OSError:
            lines = []
        for line in lines[sent:]:
            with lock:
                for conn in list(listeners):
                    try:
                        conn.sendall((line + "\n").encode())
                    except OSError:
                        listeners.remove(conn)
        sent = len(lines)
        time.sleep(0.05)


threading.Thread(target=serve_requests, daemon=True).start()
threading.Thread(target=serve_events, daemon=True).start()
with open(os.path.join(state, "hyprland.pid"), "w") as f:
    f.write(str(os.getpid()))
pump_events()
