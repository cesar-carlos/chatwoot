import contextlib
import importlib.util
import hashlib
import hmac
import pathlib
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer

spec = importlib.util.spec_from_file_location('buffer', pathlib.Path(__file__).with_name('webhook_buffer.py'))
buffer = importlib.util.module_from_spec(spec)
spec.loader.exec_module(buffer)


@contextlib.contextmanager
def server(handler):
    instance = HTTPServer(('127.0.0.1', 0), handler)
    thread = threading.Thread(target=instance.serve_forever, daemon=True)
    thread.start()
    try:
        yield instance.server_port
    finally:
        instance.shutdown()
        instance.server_close()
        thread.join()


class BufferTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.path = str(pathlib.Path(self.temp.name) / 'events.sqlite3')

    def enqueue(self, port, path='/webhooks/evolution_go/test?token=test'):
        req = urllib.request.Request(f'http://127.0.0.1:{port}{path}', data=b'{"test":true}',
                                     headers={'Content-Type': 'application/json', 'X-Hub-Signature-256': 'test'})
        return urllib.request.urlopen(req).status

    def test_committed_event_survives_server_shutdown_and_preserves_signature(self):
        with server(buffer.handler_for(self.path)) as port:
            self.assertEqual(self.enqueue(port), 202)
        with buffer.connect(self.path) as db:
            route, headers, body = db.execute('SELECT path,headers,body FROM events').fetchone()
        self.assertIn('token=test', route)
        self.assertIn('X-Hub-Signature-256', headers)
        self.assertEqual(body, b'{"test":true}')

    def test_unrelated_api_is_not_acknowledged(self):
        with server(buffer.handler_for(self.path)) as port:
            with self.assertRaises(urllib.error.HTTPError) as error:
                self.enqueue(port, '/api/v1/accounts/1/messages')
            self.assertEqual(error.exception.code, 503)

    def test_storage_failure_is_not_acknowledged(self):
        with server(buffer.handler_for(str(pathlib.Path(self.temp.name) / 'missing/events.db'))) as port:
            with self.assertRaises(urllib.error.HTTPError) as error:
                self.enqueue(port)
            self.assertEqual(error.exception.code, 503)

    def test_unknown_route_and_wrong_token_are_not_acknowledged(self):
        rules = {'/webhooks/evolution_go/test': {'kind': 'token', 'token': 'test'}}
        with server(buffer.handler_for(self.path, rules)) as port:
            self.assertEqual(self.enqueue(port), 202)
            for path, status in [('/webhooks/evolution_go/test?token=wrong', 401),
                                 ('/webhooks/evolution_go/unknown?token=test', 404)]:
                with self.assertRaises(urllib.error.HTTPError) as error:
                    self.enqueue(port, path)
                self.assertEqual(error.exception.code, status)
        with buffer.connect(self.path) as db:
            self.assertEqual(db.execute('SELECT count(*) FROM events').fetchone()[0], 1)

    def test_meta_signature_is_verified_before_storage(self):
        rules = {'/webhooks/whatsapp/test': {'kind': 'meta', 'secret': 'secret'}}
        body = b'{"entry":[]}'
        signature = 'sha256=' + hmac.new(b'secret', body, hashlib.sha256).hexdigest()
        with server(buffer.handler_for(self.path, rules)) as port:
            req = urllib.request.Request(f'http://127.0.0.1:{port}/webhooks/whatsapp/test',
                                         data=body, headers={'X-Hub-Signature-256': signature})
            self.assertEqual(urllib.request.urlopen(req).status, 202)
            req.data = b'{"entry":[1]}'
            with self.assertRaises(urllib.error.HTTPError) as error:
                urllib.request.urlopen(req)
            self.assertEqual(error.exception.code, 401)

    def test_failed_delivery_retains_event_then_success_marks_it_once(self):
        with server(buffer.handler_for(self.path)) as port:
            self.enqueue(port)
        class Target(BaseHTTPRequestHandler):
            code = 503
            calls = 0
            received = []
            def log_message(self, *_args):
                pass
            def do_POST(self):
                Target.calls += 1
                Target.received.append((self.path, self.headers.get('X-Hub-Signature-256'),
                                        self.rfile.read(int(self.headers['Content-Length']))))
                self.send_response(self.code)
                self.end_headers()
        with server(Target) as port:
            self.assertFalse(buffer.replay(self.path, port))
            with buffer.connect(self.path) as db:
                self.assertIsNone(db.execute('SELECT delivered FROM events').fetchone()[0])
            Target.code = 200
            self.assertTrue(buffer.replay(self.path, port))
            self.assertTrue(buffer.replay(self.path, port))
        self.assertEqual(Target.calls, 2)
        self.assertEqual(Target.received[-1], ('/webhooks/evolution_go/test?token=test',
                                              'test', b'{"test":true}'))


if __name__ == '__main__':
    unittest.main()
