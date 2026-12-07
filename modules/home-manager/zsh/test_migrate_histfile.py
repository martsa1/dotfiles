import os
import stat
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("migrate_histfile.py")


def run(old, new):
    return subprocess.run(
        [sys.executable, "-I", str(SCRIPT), str(old), str(new)],
        capture_output=True,
        text=True,
    )


class MigrateHistfile(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.old = self.dir / ".histfile"
        self.new = self.dir / ".zsh_history"

    def tearDown(self):
        self.tmp.cleanup()

    def test_merges_sorted_deduped_and_removes_old(self):
        self.old.write_bytes(
            b": 100:0;a\n"
            b": 300:0;multi \\\n  line\n"
            b": 500:0;shared\n"
        )
        self.new.write_bytes(b": 200:0;b\n: 500:0;shared\n: 600:0;c\n")

        res = run(self.old, self.new)

        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(
            self.new.read_bytes(),
            b": 100:0;a\n: 200:0;b\n: 300:0;multi \\\n  line\n"
            b": 500:0;shared\n: 600:0;c\n",
        )
        self.assertFalse(self.old.exists())
        self.assertEqual(stat.S_IMODE(self.new.stat().st_mode), 0o600)

    def test_new_absent_takes_old_contents(self):
        self.old.write_bytes(b": 100:0;a\n: 200:0;b\n")

        res = run(self.old, self.new)

        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.new.read_bytes(), b": 100:0;a\n: 200:0;b\n")
        self.assertFalse(self.old.exists())

    def test_old_absent_is_noop(self):
        self.new.write_bytes(b": 100:0;a\n")
        os.chmod(self.new, 0o644)

        res = run(self.old, self.new)

        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.new.read_bytes(), b": 100:0;a\n")
        self.assertEqual(stat.S_IMODE(self.new.stat().st_mode), 0o644)

    def test_unstamped_entries_kept_ahead_of_stamped(self):
        self.old.write_bytes(b": 100:0;a\n")
        self.new.write_bytes(b"plain\n: 50:0;early\n")

        res = run(self.old, self.new)

        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.new.read_bytes(), b"plain\n: 50:0;early\n: 100:0;a\n")

    def test_old_kept_when_merge_cannot_be_written(self):
        self.old.write_bytes(b": 100:0;a\n")
        locked = self.dir / "locked"
        locked.mkdir()
        new = locked / ".zsh_history"
        new.write_bytes(b": 200:0;b\n")
        os.chmod(locked, 0o500)  # old's dir stays writable, so only the merge write fails
        try:
            res = run(self.old, new)
        finally:
            os.chmod(locked, 0o700)

        self.assertNotEqual(res.returncode, 0)
        self.assertEqual(self.old.read_bytes(), b": 100:0;a\n")
        self.assertEqual(new.read_bytes(), b": 200:0;b\n")

    def test_symlinked_new_is_written_through(self):
        target = self.dir / "real_history"
        target.write_bytes(b": 200:0;b\n")
        self.new.symlink_to(target)
        self.old.write_bytes(b": 100:0;a\n")

        res = run(self.old, self.new)

        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertTrue(self.new.is_symlink())
        self.assertEqual(target.read_bytes(), b": 100:0;a\n: 200:0;b\n")

    def test_dangling_backslash_at_eof_does_not_swallow_next_entry(self):
        self.old.write_bytes(b": 100:0;echo foo\\")
        self.new.write_bytes(b": 200:0;b\n")

        res = run(self.old, self.new)

        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.new.read_bytes(), b": 100:0;echo foo\n: 200:0;b\n")

    def test_backslash_before_final_newline_gains_no_blank_line(self):
        self.old.write_bytes(b": 100:0;echo foo\\\n")
        self.new.write_bytes(b": 200:0;b\n")

        res = run(self.old, self.new)

        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.new.read_bytes(), b": 100:0;echo foo\n: 200:0;b\n")

    def test_unstamped_repeats_are_not_collapsed(self):
        self.old.write_bytes(b": 100:0;a\n")
        self.new.write_bytes(b"ls\ncd x\nls\n")

        res = run(self.old, self.new)

        self.assertEqual(res.returncode, 0, res.stderr)
        self.assertEqual(self.new.read_bytes(), b"ls\ncd x\nls\n: 100:0;a\n")


if __name__ == "__main__":
    unittest.main()
