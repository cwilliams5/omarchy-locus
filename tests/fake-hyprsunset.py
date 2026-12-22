#!/usr/bin/env python3
"""A stand-in for hyprsunset's control socket, for tests/service.test.sh.

It speaks the protocol `hyprctl hyprsunset` uses: one request per connection,
a reply without a newline, and the connection left for the client to close.
Its temperature and gamma live in files in STATE_DIR (`sunset`, `gamma`), so
the test and the stand-in hyprctl read and change the same values. Every
request is appended to `requests.txt`. While a file named `hang` exists it
accepts requests and never answers, like a hung hyprsunset; while `close`
exists it reads a request and closes the connection without answering, like
a hyprsunset exiting mid-request. A client that doesn't close its connection
within 3 s of the answer is noted in `leftopen.txt` (the real one serves one
client at a time, so it would block every other).

Usage: python3 -I fake-hyprsunset.py SOCKET STATE_DIR
"""
import os
import socket
import sys
import threading
import time

path, state = sys.argv[1], sys.argv[2]


def read(name, default):
    # The test sets these with a plain `echo 4000 > file`, which empties the
    # file first: read in that instant, it passed for a restarted hyprsunset's
    # 6000. An empty file is a write under way, so read again.
    for _ in range(100):
        try:
            with open(os.path.join(state, name)) as f:
                text = f.read().strip()
        except OSError:
            return default
        if text:
            return text
        time.sleep(0.002)
    return default


def write(name, value):
    with open(os.path.join(state, name), "w") as f:
        f.write(value)


def answer(parts):
    if parts[:1] == ["temperature"]:
        if len(parts) == 1:
            return read("sunset", "6000")
        # hyprsunset 0.4.0 keeps 1000K to 20000K.
        write("sunset", str(max(1000, min(20000, int(parts[1])))))
        write("identity", "0")
        return "ok"
    if parts == ["identity", "get"]:
        # hyprsunset 0.4.0 answers this one (Locus doesn't ask).
        return "true" if read("identity", "0") == "1" else "false"
    if parts[:1] == ["identity"]:
        # As hyprsunset 0.4.0: the matrix is reset, but `temperature` keeps
        # reporting the last value set. The `identity` file says which.
        write("identity", "1")
        return "ok"
    if parts[:1] == ["gamma"]:
        if len(parts) == 1:
            return read("gamma", "100")
        # While `failgamma` exists, a gamma change is refused.
        if os.path.exists(os.path.join(state, "failgamma")):
            return "Invalid gamma value"
        write("gamma", parts[1])
        return "ok"
    return "unknown request"


log_lock = threading.Lock()


def handle(conn):
    try:
        conn.settimeout(2)
        data = conn.recv(256).decode(errors="replace").strip()
        with log_lock, open(os.path.join(state, "requests.txt"), "a") as log:
            log.write(data + "\n")
        if os.path.exists(os.path.join(state, "hang")):
            time.sleep(30)
            return
        if os.path.exists(os.path.join(state, "close")):
            return
        reply = answer(data.split())
        # While `slowreply` exists, the change is made at once and the answer
        # comes later (1.8 s, or the seconds the file holds): a send still in
        # flight, and the sends queued behind it.
        slow = os.path.join(state, "slowreply")
        if os.path.exists(slow):
            try:
                with open(slow) as f:
                    delay = float(f.read().strip() or "1.8")
            except (OSError, ValueError):
                delay = 1.8
            time.sleep(delay)
        conn.sendall(reply.encode())
        # Left open, as hyprsunset does: the client closes it. The real one
        # serves one client at a time, so a connection left open would block
        # every other: noted in `leftopen.txt` for the test to fail on.
        conn.settimeout(3)
        try:
            conn.recv(16)
        except socket.timeout:
            with log_lock, open(os.path.join(state, "leftopen.txt"), "a") as log:
                log.write(data + "\n")
    except OSError:
        pass
    finally:
        conn.close()


try:
    os.unlink(path)
except FileNotFoundError:
    pass
server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
server.bind(path)
server.listen(16)
write("server.pid", str(os.getpid()))
while True:
    conn, _ = server.accept()
    threading.Thread(target=handle, args=(conn,), daemon=True).start()
