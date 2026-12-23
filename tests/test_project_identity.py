"""The fork must keep its own commands, app identity, and update trust."""

from pathlib import Path
import plistlib
import tomllib

from mac_bot import update
from mac_bot.cli import build_parser

ROOT = Path(__file__).resolve().parents[1]


def test_python_and_native_app_identity_match_the_fork():
    project = tomllib.loads((ROOT / "pyproject.toml").read_text())["project"]
    assert project["name"] == "mac-bot"
    assert project["scripts"] == {"mac": "mac_bot.cli:main"}
    assert build_parser().prog == "mac"
    info = plistlib.loads((ROOT / "app/Resources/Mac-Info.plist").read_bytes())
    assert info["CFBundleIdentifier"] == "ai.creativalabs.mac.app"
    assert info["CFBundleName"] == "Mac Bot"


def test_default_updates_do_not_contact_upstream_or_trust_its_key(monkeypatch):
    monkeypatch.delenv(update.TEST_FEED_ENV, raising=False)
    monkeypatch.delenv(update.TEST_KEYS_ENV, raising=False)

    def unexpected_fetch(*args, **kwargs):
        raise AssertionError("An unconfigured Mac release feed must not make network requests")

    monkeypatch.setattr(update, "fetch", unexpected_fetch)
    result = update.check("0.1.5", "macos-arm64")
    assert result["status"] == "no_key"
    assert result["releases_url"] == "https://github.com/creativalabsai-products/Mac-Bot/releases"
