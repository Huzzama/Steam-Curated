import json
import os
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")


@pytest.fixture(autouse=True)
def _no_network(monkeypatch):
    """Tests never go online. Views start background fetches (Steam prices, updates); with
    the network they could still be running when pytest exits, and a thread touching Qt
    objects during interpreter shutdown crashed the run (segfault after "75 passed")."""
    import socket

    def offline(*_a, **_k):
        raise OSError("network is disabled in tests")
    monkeypatch.setattr(socket.socket, "connect", offline)
    monkeypatch.setattr(socket, "create_connection", offline)


def pytest_sessionfinish(session, exitstatus):
    """Let background work finish and close the windows tests left open."""
    import threading
    import time
    session.config._final_status = int(exitstatus)
    deadline = time.monotonic() + 15
    for t in threading.enumerate():
        if t is not threading.main_thread():
            t.join(max(0.0, deadline - time.monotonic()))
    try:
        from PySide6.QtWidgets import QApplication
        app = QApplication.instance()
        if app is not None:
            for w in app.topLevelWidgets():
                w.close()
                w.deleteLater()
            app.processEvents()
    except Exception:            # noqa: BLE001 — teardown must not fail the run
        pass


def pytest_unconfigure(config):
    """Leave without Python's shutdown: PySide6 can crash while destroying Qt objects at
    interpreter exit (segfault/abort after every test passed). The exit code is pytest's."""
    if hasattr(config, "_final_status"):
        sys.stdout.flush()
        sys.stderr.flush()
        os._exit(config._final_status)


@pytest.fixture()
def data_dir(tmp_path, monkeypatch):
    """Point every repository/settings file at a temp folder."""
    import config
    import data.repository as repo
    import data.purchase_repository as prepo
    import ui.settings_loader as sl
    monkeypatch.setattr(config, "BASE_DIR", tmp_path)
    (tmp_path / "assets" / "covers").mkdir(parents=True)
    repo._invalidate()
    prepo.invalidate()
    from services import deal_history, price_history
    deal_history.reset_cache()
    price_history._log_cache = None
    if hasattr(sl, "_cache"):
        sl._cache = None
    yield tmp_path
    repo._invalidate()
    prepo.invalidate()


@pytest.fixture(scope="session")
def qapp():
    from PySide6.QtWidgets import QApplication
    from ui import theme
    app = QApplication.instance() or QApplication([])
    theme.apply(app)
    import i18n
    i18n.load_locale("en")
    return app


def sample_games():
    from data.models import Game, PriceInfo, PriceHistory
    return [
        Game(0, "Elden Ring", "1245620", "", "Action RPG", 2022, "FromSoftware", "Bandai Namco", "", "",
             "S", "Wishlist", PriceInfo(35.99, 59.99, "USD", 40, True), PriceHistory(29.99, "2025-06-27", 50, None, None)),
        Game(0, "Hades II", "1145350", "", "Roguelike", 2024, "Supergiant", "Supergiant", "", "",
             "A", "Wishlist", PriceInfo(29.99, 29.99, "USD", 0, False), None),
        Game(0, "Celeste", "504230", "", "Platformer", 2018, "Maddy", "Maddy", "", "",
             "C", "Purchased", PriceInfo(4.99, 19.99, "USD", 75, True), None),
    ]
