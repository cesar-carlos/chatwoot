#!/usr/bin/env python3
"""Temporary, loopback-only webhook retention during a maintenance window.

The SQLite file contains credentials and customer payloads. Keep its directory
private, retain it for rollback, and never commit it. Delivery is at least once;
the application remains responsible for authentication and deduplication.
"""

import argparse
import contextlib
import json
import os
import sqlite3
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer

PREFIXES = ('/webhooks/evolution_go/', '/webhooks/whatsapp/', '/webhooks/wavoip/')
MAX_BODY = 64 * 1024 * 1024
HOP_HEADERS = {'connection', 'keep-alive', 'proxy-authenticate', 'proxy-authorization',
               'te', 'trailer', 'transfer-encoding', 'upgrade', 'content-length'}


@contextlib.contextmanager
def connect(path):
    db = sqlite3.connect(path, timeout=30)
    try:
        db.execute('PRAGMA synchronous=FULL')
        db.execute('CREATE TABLE IF NOT EXISTS events '
                   '(id INTEGER PRIMARY KEY, path TEXT, headers TEXT, body BLOB, '
                   'received REAL, delivered REAL, status INTEGER)')
        db.commit()
        with db:
            yield db
    finally:
        db.close()


def handler_for(path):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_args):
            pass  # Paths contain authentication tokens.

        def respond(self, status, body=b''):
            self.send_response(status)
            self.send_header('Content-Length', str(len(body)))
            self.send_header('Connection', 'close')
            if status == 503:
                self.send_header('Retry-After', '60')
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            self.respond(503, b'Maintenance in progress')

        do_HEAD = do_GET
        do_PUT = do_GET
        do_PATCH = do_GET
        do_DELETE = do_GET

        def do_POST(self):
            self.connection.settimeout(30)
            if not self.path.startswith(PREFIXES):
                return self.respond(503, b'Maintenance in progress')
            try:
                size = int(self.headers.get('Content-Length', '-1'))
            except ValueError:
                return self.respond(400)
            if size < 0:
                return self.respond(411)
            if size > MAX_BODY:
                return self.respond(413)
            body = self.rfile.read(size)
            if len(body) != size:
                return self.respond(400)
            headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP_HEADERS}
            try:
                with connect(path) as db:
                    db.execute('INSERT INTO events(path,headers,body,received) VALUES(?,?,?,?)',
                               (self.path, json.dumps(headers), body, time.time()))
            except (sqlite3.Error, OSError):
                return self.respond(503)
            self.respond(202)  # Acknowledge only after the durable transaction commits.
    return Handler


def replay(path, port):
    class NoRedirect(urllib.request.HTTPRedirectHandler):
        def redirect_request(self, *_args, **_kwargs):
            return None
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
    delivered = 0
    with connect(path) as db:
        rows = db.execute('SELECT id,path,headers,body FROM events '
                          'WHERE delivered IS NULL ORDER BY id LIMIT 100').fetchall()
    for event_id, route, headers, body in rows:
        request = urllib.request.Request(f'http://127.0.0.1:{port}{route}', data=body,
                                         headers=json.loads(headers), method='POST')
        try:
            with opener.open(request, timeout=30) as response:
                status = response.status
        except urllib.error.HTTPError as error:
            status = error.code
        except (urllib.error.URLError, TimeoutError, OSError):
            status = 0
        with connect(path) as db:
            db.execute('UPDATE events SET status=?,delivered=? WHERE id=?',
                       (status, time.time() if 200 <= status < 300 else None, event_id))
        if not 200 <= status < 300:
            print(json.dumps({'stopped_at_id': event_id, 'status': status, 'delivered': delivered}))
            return False
        delivered += 1
    print(json.dumps({'delivered': delivered}))
    return True


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['serve', 'replay', 'stats'])
    parser.add_argument('--database', required=True)
    parser.add_argument('--port', type=int, default=3101)
    args = parser.parse_args()
    if args.action == 'serve':
        with connect(args.database):
            pass
        HTTPServer(('127.0.0.1', args.port), handler_for(args.database)).serve_forever()
    elif args.action == 'replay':
        raise SystemExit(0 if replay(args.database, args.port) else 1)
    else:
        with connect(args.database) as db:
            total, pending = db.execute('SELECT count(*),count(*) FILTER '
                                       '(WHERE delivered IS NULL) FROM events').fetchone()
        print(json.dumps({'total': total, 'pending': pending}))


if __name__ == '__main__':
    main()
