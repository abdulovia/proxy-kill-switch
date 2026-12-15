#!/usr/bin/env python3
"""A proxy for the tests that is no proxy: it takes connections on one port of
this computer, notes what it is asked, answers what makes curl go on, and
closes. It speaks enough of HTTP and of SOCKS5 for the real curl to show how it
talks to a proxy, and how it hands over a password.

    probe-proxy.py <file to note into>

prints the port it listens on, then serves until it is stopped. Each connection
is noted as a block that starts with a line of dashes. For GET /connections it
answers what a proxy client's API would: one connection, to a.example.com, that
leaves through the proxy.
"""
import socket
import sys
import threading

note = open(sys.argv[1], "ab", buffering=0)
noting = threading.Lock()
CONNECTIONS = b'{"connections":[{"metadata":{"host":"a.example.com"},"chains":["proxy","exit"]}]}'


def noted(what):
    with noting:
        note.write(b"----\n" + what + b"\n")


def more(conn, what):
    """What else the client sends, for a short while."""
    conn.settimeout(3)
    try:
        return what + conn.recv(4096)
    except OSError:
        return what


def serve(conn):
    first = more(conn, b"")
    if not first:
        conn.close()
        return
    noted(first)
    if first[:1] == b"\x05":  # SOCKS5: the greeting, then the password, then the request
        methods = first[2:2 + first[1]]
        with_password = 2 in methods
        conn.sendall(b"\x05\x02" if with_password else b"\x05\x00")
        if with_password:
            noted(b"password " + more(conn, b""))
            conn.sendall(b"\x01\x00")
        noted(b"request " + more(conn, b""))
        conn.sendall(b"\x05\x00\x00\x01\x7f\x00\x00\x01\x00\x00")
        more(conn, b"")
    elif first.startswith(b"CONNECT"):
        head = first
        while b"\r\n\r\n" not in head:
            head = more(conn, head)
        noted(b"head " + head)
        conn.sendall(b"HTTP/1.1 200 Connection established\r\n\r\n")
        more(conn, b"")
    elif first.startswith(b"GET"):
        head = first
        while b"\r\n\r\n" not in head:
            head = more(conn, head)
        noted(b"head " + head)
        body = CONNECTIONS if b"/connections" in head else b""
        status = b"200 OK" if body else b"404 Not Found"
        conn.sendall(
            b"HTTP/1.1 " + status
            + b"\r\nContent-Length: " + str(len(body)).encode()
            + b"\r\nConnection: close\r\n\r\n" + body
        )
    conn.close()


listener = socket.socket()
listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
listener.bind(("127.0.0.1", 0))
listener.listen(16)
print(listener.getsockname()[1], flush=True)
while True:
    connection, _ = listener.accept()
    threading.Thread(target=serve, args=(connection,), daemon=True).start()
