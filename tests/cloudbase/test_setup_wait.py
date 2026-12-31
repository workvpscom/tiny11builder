"""Setup completion gate; the registry and the clock are simulated."""
import unittest
from unittest.mock import patch
from test_day2_plugin import module

DONE = {'SystemSetupInProgress': 0, 'OOBEInProgress': 0, 'ImageState': 'IMAGE_STATE_COMPLETE'}


class SetupWaitTests(unittest.TestCase):
    def wait(self, *states):
        remaining = list(states)
        backend = object.__new__(module.WindowsBackend)
        backend.setup_state = lambda: remaining.pop(0) if len(remaining) > 1 else remaining[0]
        with patch.object(module.time, 'sleep') as sleep:
            backend.wait_for_setup()
        return sleep.call_count

    def test_finished_setup_returns_immediately(self):
        self.assertEqual(self.wait(DONE), 0)

    def test_each_unfinished_signal_keeps_waiting(self):
        for change in ({'SystemSetupInProgress': 1}, {'OOBEInProgress': 1}, {'ImageState': 'IMAGE_STATE_UNDEPLOYABLE'}):
            with self.subTest(change):
                self.assertEqual(self.wait({**DONE, **change}, DONE), 1)

    def test_setup_that_never_finishes_is_an_error(self):
        with self.assertRaisesRegex(RuntimeError, 'Windows Setup did not finish'):
            self.wait({**DONE, 'OOBEInProgress': 1})


if __name__ == '__main__':
    unittest.main()
