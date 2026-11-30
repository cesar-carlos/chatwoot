#!/usr/bin/env python3
"""Snapshot Redis DB 0 and restore only to the dedicated loopback migration port.

Run capture only after all application writers have stopped. Expiring keys keep
their absolute expiry; persistent Sidekiq queues keep their original payloads.
The private SQLite artifact is a backup, not an application database.
"""
import argparse
import os
import socket
import sqlite3
import time


class Redis:
    def __init__(self, port):
        self.socket = socket.create_connection(('127.0.0.1', port), timeout=30)
        self.stream = self.socket.makefile('rb')

    def close(self):
        self.stream.close()
        self.socket.close()

    def command(self, *args):
        parts = [a if isinstance(a, bytes) else str(a).encode() for a in args]
        self.socket.sendall(b'*%d\r\n' % len(parts) + b''.join(
            b'$%d\r\n' % len(p) + p + b'\r\n' for p in parts))
        return self.read()

    def read(self):
        kind, line = self.stream.read(1), self.stream.readline().rstrip(b'\r\n')
        if kind == b'+':
            return line
        if kind == b':':
            return int(line)
        if kind == b'-':
            raise RuntimeError('Redis rejected migration command; inspect configuration')
        if kind == b'$':
            size = int(line)
            if size == -1:
                return None
            result = self.stream.read(size)
            if len(result) != size or self.stream.read(2) != b'\r\n':
                raise RuntimeError('Incomplete Redis payload')
            return result
        if kind == b'*':
            return [self.read() for _ in range(int(line))]
        raise RuntimeError('Invalid Redis response')


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['capture', 'restore'])
    parser.add_argument('file')
    args = parser.parse_args()
    if args.action == 'capture' and os.path.exists(args.file):
        raise SystemExit('Refusing to overwrite an existing snapshot')
    if args.action == 'restore' and not os.path.isfile(args.file):
        raise SystemExit('Snapshot does not exist')
    client = Redis(6379 if args.action == 'capture' else 56379)
    db = sqlite3.connect(args.file)
    try:
        client.command('SELECT', 0)
        if args.action == 'capture':
            db.execute('CREATE TABLE keys (name BLOB PRIMARY KEY, payload BLOB, expires REAL)')
            cursor = b'0'
            while True:
                cursor, keys = client.command('SCAN', cursor, 'COUNT', 100)
                for key in keys:
                    payload = client.command('DUMP', key)
                    ttl = client.command('PTTL', key)
                    if payload is not None and ttl != -2:
                        db.execute('INSERT OR REPLACE INTO keys VALUES (?,?,?)',
                                   (key, payload, time.time() + ttl / 1000 if ttl >= 0 else None))
                if cursor == b'0':
                    break
            db.commit()
            print('Captured DB 0 keys:', db.execute('SELECT count(*) FROM keys').fetchone()[0])
        else:
            # This port is reserved for the new Chatwoot Redis; never flush 6379.
            client.command('FLUSHDB')
            copied = 0
            for key, payload, expires in db.execute('SELECT name,payload,expires FROM keys'):
                ttl = max(1, int((expires - time.time()) * 1000)) if expires else 0
                if expires and expires <= time.time():
                    continue
                client.command('RESTORE', key, ttl, payload, 'REPLACE')
                copied += 1
            print('Restored dedicated DB 0 keys:', copied)
    finally:
        db.close()
        client.close()


if __name__ == '__main__':
    main()
