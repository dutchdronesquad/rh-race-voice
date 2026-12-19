"""Verify Sendspin uses standard JSON without vulnerable or temporary parsers."""
# ruff: noqa: PT009

from __future__ import annotations

import subprocess
import sys
import unittest
from pathlib import Path

import aiosendspin


class JSONSecurityTests(unittest.TestCase):
    """Check clean-process imports in normal and bundled service layouts."""

    def test_virtual_environment_parser(self) -> None:
        """Normal startup must not need upstream or replacement orjson packages."""
        self._check_parser([])

    def test_bundled_parser(self) -> None:
        """Bundled dependencies must work without processing startup hooks."""
        self._check_parser(["-S"])

    def _check_parser(self, flags: list[str]) -> None:
        site_packages = str(Path(aiosendspin.__file__).parent.parent)
        script = """
import sys
sys.path.insert(0, sys.argv[1])
from importlib.metadata import distributions
import aiosendspin.server
from aiosendspin.models.core import DeviceInfo
from aiosendspin.util import json_loads
assert not {'orjson', 'meteorjson', 'meteorjson-orjson'} & {
    d.metadata['Name'] for d in distributions()
}
assert not {'orjson', 'meteorjson', '_meteorjson_orjson'} & set(sys.modules)
payload = json_loads(
    '{"product_name":"Race Voice","manufacturer":"DDS",'
    '"admin":false,"group:tkim2bobgfja6gmln7n":true}'
)
assert payload['admin'] is False
assert payload['group:tkim2bobgfja6gmln7n'] is True
model = DeviceInfo.from_dict(payload)
assert DeviceInfo.from_json(model.to_json()) == model
"""
        result = subprocess.run(  # noqa: S603
            [sys.executable, *flags, "-c", script, site_packages],
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
