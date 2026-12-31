"""check_acceptance.py: which acceptance results pass or fail."""
import contextlib
import copy
import io
import json
import pathlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from check_acceptance import evaluate, main

GOOD = {
    'OwnCredential': {'Success': True}, 'WrongCredential': {'Success': False, 'Win32Error': 1326},
    'VioScsi': {'State': 'Running'}, 'AppliedState': {'result': 'Applied', 'access_ready': True},
    'RDPPolicy': {'fDenyTSConnections': 0}, 'RDPFirewall': {'Enabled': 'True'}, 'RDPListener': [{'LocalPort': 3389}],
    'RDPCertificateBinding': {'UserAuthenticationRequired': 1}, 'LockoutThreshold': 'Never',
    'WebView2Installed': True,
}


class EvaluateTests(unittest.TestCase):
    def result(self, **changes):
        return evaluate({**copy.deepcopy(GOOD), **changes})

    def test_good_result_passes(self):
        self.assertEqual(self.result(), [])

    def test_each_requirement_can_fail(self):
        for key in GOOD:
            with self.subTest(key):
                self.assertEqual(len(self.result(**{key: None})), 1)

    def test_guest_error_is_reported_when_there_is_no_result(self):
        with tempfile.NamedTemporaryFile('w', suffix='.json') as stream, contextlib.redirect_stdout(io.StringIO()) as output:
            json.dump({'exitcode': 1, 'err-data': 'guest failure'}, stream)
            stream.flush()
            self.assertEqual(main(stream.name), 1)
        self.assertIn('guest failure', output.getvalue())


if __name__ == '__main__':
    unittest.main()
