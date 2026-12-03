#!/usr/bin/env python3
"""OST-211 iskelet (KIRMIZI-önce): her şeyi kabul eder; gerçek denetim sonraki commit'te."""
import getpass  # noqa: F401  (gerçek denetimde kullanılır)
import socket  # noqa: F401
import sys

EXPECTED_SUITES = (
    "integration_test/guitar_course_smoke_test.dart",
    "integration_test/production_main_boot_test.dart",
)


class InputError(Exception):
    pass


def parse_jsonl(text):
    return []


def validate_results(events, meta, expected=EXPECTED_SUITES, expect_commit=None):
    return []


def sanitize_text(text, root):
    return text


def main(argv=None):
    return 0


if __name__ == "__main__":
    sys.exit(main())
