import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, os.path.dirname(__file__))
import shard_test_files as s  # noqa: E402

REPO_TEST_DIR = Path(__file__).resolve().parent.parent / "test"


def make_tree(d, names):
    for n in names:
        p = Path(d, n)
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text("")


class ShardTest(unittest.TestCase):
    def test_listing_rule_matches_flutter(self):
        with tempfile.TemporaryDirectory() as d:
            make_tree(d, ["b_test.dart", "a_test.dart", "sub/c_test.dart", "hit_test.dart.bak", "helper.dart",
                          "sub/deep/d_test.dart", "mytest.dart"])
            got = [Path(p).relative_to(d).as_posix() for p in s.all_files(d)]
            self.assertEqual(got, sorted(["b_test.dart", "a_test.dart", "sub/c_test.dart", "sub/deep/d_test.dart"]))

    def test_shards_are_disjoint_and_cover_all_for_several_totals(self):
        files = [f"test/f{i:03d}_test.dart" for i in range(37)]
        for total in (1, 2, 4, 6, 7, 37):
            parts = [s.shard(files, total, i) for i in range(total)]
            flat = [f for part in parts for f in part]
            self.assertEqual(len(flat), len(set(flat)), total)
            self.assertEqual(sorted(flat), files, total)

    def test_round_robin_spreads_neighbours(self):
        files = [f"t{i}_test.dart" for i in range(6)]
        self.assertEqual(s.shard(files, 3, 0), ["t0_test.dart", "t3_test.dart"])

    def test_empty_or_bad_shard_is_error(self):
        files = ["a_test.dart", "b_test.dart"]
        with self.assertRaises(ValueError):
            s.shard(files, 3, 2)
        with self.assertRaises(ValueError):
            s.shard(files, 2, 2)
        with self.assertRaises(ValueError):
            s.shard(files, 0, 0)
        self.assertEqual(s.main(["x", "3", "2", "/nonexistent-dir"]), 2)

    def test_real_tree_all_six_shards_non_empty_and_complete(self):
        files = s.all_files(str(REPO_TEST_DIR))
        self.assertGreater(len(files), 6)
        flat = [f for i in range(6) for f in s.shard(files, 6, i)]
        self.assertEqual(sorted(flat), files)


if __name__ == "__main__":
    unittest.main()
