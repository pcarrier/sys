"""No network or pool access needed. Run python3 -m unittest in this directory."""
import unittest
from unittest.mock import patch

import replicate as r


class ReplicationTest(unittest.TestCase):
    def setUp(self):
        self.backup = r.Backup.__new__(r.Backup)
        self.backup.dest = r.ROOT + "/i0"
        self.src = "rpool/root"
        self.dest = self.backup.dest + "/root"
        self.old = "hound-20261001T010500Z"
        self.new = self.backup.tag = "hound-20261001T020500Z"
        self.bookmark = f"{self.src}#{self.old}"
        self.backup.guids = {self.bookmark: "123", f"{self.src}@{self.new}": "456",
                             f"{self.src}#{self.new}": "456"}
        self.output = self.enterContext(patch.object(r, "output"))
        self.run = self.enterContext(patch.object(r.sp, "run"))
        self.send = self.enterContext(patch.object(self.backup, "send"))
        self.remote = self.enterContext(patch.object(self.backup, "remote"))
        self.props = f"{r.ROOT}\tnone\toff\tno\ton"
        self.tip = f"{self.dest}@{self.old}\t123"

    def test_bookmark_after_source_pruning(self):
        self.output.side_effect = [self.dest, self.props, "-", self.tip]
        self.backup.transfer(self.src)
        self.send.assert_called_once_with(self.dest, self.new, "456", "-L", "-i",
                                          self.bookmark, f"{self.src}@{self.new}")

    def test_mismatch_refuses_overwrite(self):
        self.output.side_effect = [self.dest, self.props, "-", self.tip + "9"]
        with self.assertRaisesRegex(RuntimeError, "GUID mismatch"):
            self.backup.transfer(self.src)
        self.run.assert_not_called()
        self.send.assert_not_called()

    def test_resume_before_incremental(self):
        self.backup.guids[f"{self.src}@{self.old}"] = "123"
        token = f"    toname: '{self.src}@{self.old}'\n    toguid: 123"
        self.output.side_effect = [self.dest, self.props, "1-abc", token, self.tip]
        self.backup.transfer(self.src)
        self.assertEqual(self.send.call_args_list[0].args, (self.dest, self.old, "123", "-t", "1-abc"))
        self.assertEqual(self.send.call_count, 2)

    def test_unrelated_partial_is_untouched(self):
        token = f"    toname: 'rpool/nix@{self.old}'\n    toguid: 123"
        self.output.side_effect = [self.dest, self.props, "1-abc", token]
        with self.assertRaisesRegex(RuntimeError, "Unexpected resume target"):
            self.backup.transfer(self.src)
        self.run.assert_not_called()
        self.send.assert_not_called()

    def test_prune_requires_complete_set(self):
        self.output.return_value = f"{self.dest}@{self.new}\t123"
        with self.assertRaisesRegex(RuntimeError, "No new complete"):
            self.backup.prune(30)
        self.run.assert_not_called()
        self.remote.assert_not_called()

    def test_rolling_retention_keeps_hourly_points(self):
        now = 1_800_000_000
        history = [(hours, now - hours * 3600) for hours in range(800)]
        history.append(("expired", now - 30 * 86400 - 1))
        with patch.object(r.time, "time", return_value=now):
            self.assertEqual(r.retention(history, 30), set(range(721)))

    def test_prune_expires_only_old_managed_snapshots(self):
        now = 1_800_000_000
        cutoff = now - 30 * 86400
        boundary = "hound-20261001T010501Z"
        datasets = [self.backup.dest + src.removeprefix("rpool") for src in r.SOURCES]
        self.output.return_value = "\n".join(
            f"{dest}@{tag}\t{created}"
            for tag, created in [(self.old, cutoff - 1), ("manual", cutoff - 1),
                                 (boundary, cutoff), (self.new, now)]
            for dest in datasets
        )
        with patch.object(r.time, "time", return_value=now):
            self.backup.prune(30)
        self.assertEqual(self.run.call_count, len(datasets))
        for dest in datasets:
            self.run.assert_any_call(["sudo", "-n", "zfs", "destroy", f"{dest}@{self.old}"],
                                     check=True)


if __name__ == "__main__":
    unittest.main()
