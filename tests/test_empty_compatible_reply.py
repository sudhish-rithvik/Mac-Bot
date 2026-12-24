import asyncio
import pytest
from mac_bot.providers import openai_compatible as adapter
from mac_bot.providers.base import Message, ProviderError


@pytest.mark.parametrize("reason, message", [("length", "response budget"), ("stop", "returned no answer")])
def test_reasoning_only_reply_reports_a_useful_error(monkeypatch, reason, message):
    async def events(*args, **kwargs):
        yield {"choices": [{"delta": {"reasoning": "private reasoning"}}]}
        yield {"choices": [{"delta": {}, "finish_reason": reason}]}

    monkeypatch.setattr(adapter, "sse_json", events)

    async def run():
        p = adapter.OpenAICompatibleProvider("local-model", None, "http://127.0.0.1:11434/v1")
        return [s async for s in p.stream([Message("user", "hello")])]

    with pytest.raises(ProviderError, match=message) as err:
        asyncio.run(run())
    assert "private reasoning" not in str(err.value)
