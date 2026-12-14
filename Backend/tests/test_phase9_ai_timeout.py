"""
Phase 9 — GeminiClient bounded-timeout regression tests.

A half-open provider socket previously hung the unit gate indefinitely because
GeminiClient.generate_content / generate_content_stream omitted request_options.
"""

from types import SimpleNamespace

import google.generativeai as genai
import pytest

from utils.gemini_client import GeminiClient


class _FakeModel:
    def __init__(self):
        self.calls = []

    def generate_content(self, prompt, **kwargs):
        self.calls.append(kwargs)
        if kwargs.get("stream"):
            return iter([SimpleNamespace(text="chunk")])
        return SimpleNamespace(text="ok")


@pytest.fixture
def fake_model(monkeypatch) -> _FakeModel:
    model = _FakeModel()
    monkeypatch.setenv("GOOGLE_API_KEY", "unit-test-placeholder-key")
    monkeypatch.setattr(genai, "configure", lambda **kwargs: None)
    monkeypatch.setattr(genai, "GenerativeModel", lambda *args, **kwargs: model)
    return model


def test_generate_content_passes_bounded_timeout(fake_model: _FakeModel):
    client = GeminiClient(request_timeout=7)
    assert client.generate_content("Explain inertia") == "ok"
    assert fake_model.calls[-1]["request_options"] == {"timeout": 7}


def test_generate_content_stream_passes_bounded_timeout(fake_model: _FakeModel):
    client = GeminiClient(request_timeout=5)
    assert list(client.generate_content_stream("Explain inertia")) == ["chunk"]
    assert fake_model.calls[-1]["request_options"] == {"timeout": 5}
