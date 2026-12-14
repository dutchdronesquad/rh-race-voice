"""Verify the Sendspin dependency uses the patched parser in both layouts."""
# ruff: noqa: PT009

from __future__ import annotations

import subprocess
import sys
import unittest
from pathlib import Path

import meteorjson


class JSONSecurityTests(unittest.TestCase):
    """Check cold-process imports, including the Debian target directory layout."""

    def test_virtual_environment_parser(self) -> None:
        """Normal startup must load the shim without upstream orjson installed."""
        self._check_parser([])

    def test_bundled_parser(self) -> None:
        """Process bundled .pth files before importing the service dependencies."""
        self._check_parser(["-S"])

    def _check_parser(self, flags: list[str]) -> None:
        site_packages = str(Path(meteorjson.__file__).parent.parent)
        script = """
import site
import sys
site.addsitedir(sys.argv[1])
from importlib.metadata import distributions
import aiosendspin.server
import meteorjson
import orjson
assert orjson is meteorjson
assert not any(d.metadata['Name'] == 'orjson' for d in distributions())
assert orjson.loads(b'{"admin":false,"group:tkim2bobgfja6gmln7n":true}') == {
    'admin': False, 'group:tkim2bobgfja6gmln7n': True,
}
"""
        result = subprocess.run(  # noqa: S603
            [sys.executable, *flags, "-c", script, site_packages],
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
