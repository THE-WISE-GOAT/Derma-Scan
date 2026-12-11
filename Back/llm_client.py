"""Small OpenAI-compatible LLM client.

Works with OpenRouter (default), OpenAI, vLLM, LM Studio or any endpoint that
speaks ``POST <base_url>/chat/completions``. No local Ollama is needed.
"""

import json
import logging
import os
import time
from typing import Any, Dict, List, Optional

import httpx

logger = logging.getLogger(__name__)

DEFAULT_BASE_URL = "https://openrouter.ai/api/v1"
DEFAULT_MODEL = "google/gemini-2.0-flash-001"


def _env_float(name: str, default: float) -> float:
    try:
        return float(os.getenv(name, default))
    except (TypeError, ValueError):
        return default


def _env_int(name: str, default: int) -> int:
    try:
        return int(os.getenv(name, default))
    except (TypeError, ValueError):
        return default


class LLMClient:
    """Thin wrapper around an OpenAI-compatible chat completions endpoint."""

    def __init__(
        self,
        base_url: Optional[str] = None,
        api_key: Optional[str] = None,
        model: Optional[str] = None,
        timeout: Optional[float] = None,
        max_retries: Optional[int] = None,
    ):
        self.base_url = (
            base_url or os.getenv("LLM_BASE_URL") or DEFAULT_BASE_URL
        ).rstrip("/")
        self.api_key = api_key if api_key is not None else os.getenv("LLM_API_KEY", "")
        self.model = model or os.getenv("LLM_MODEL") or DEFAULT_MODEL
        self.timeout = timeout if timeout is not None else _env_float("LLM_TIMEOUT", 30.0)
        self.max_retries = (
            max_retries if max_retries is not None else _env_int("LLM_MAX_RETRIES", 2)
        )
        self.backoff = _env_float("LLM_RETRY_BACKOFF", 1.5)

    # ------------------------------------------------------------------ #
    # Helpers
    # ------------------------------------------------------------------ #
    @property
    def is_configured(self) -> bool:
        """True when the endpoint can be called (key optional for local hosts)."""
        local = any(
            host in self.base_url for host in ("127.0.0.1", "localhost", "0.0.0.0")
        )
        return bool(self.api_key) or local

    def _headers(self) -> Dict[str, str]:
        headers = {"Content-Type": "application/json"}
        if self.api_key:
            headers["Authorization"] = f"Bearer {self.api_key}"
        # OpenRouter asks for these; other providers ignore them.
        headers["HTTP-Referer"] = os.getenv(
            "LLM_APP_URL", "https://derma-scan.anupguragain.com.np"
        )
        headers["X-Title"] = os.getenv("LLM_APP_NAME", "DermaScan AI")
        return headers

    def _payload(
        self,
        messages: List[Dict[str, str]],
        temperature: float,
        max_tokens: int,
        json_mode: bool,
    ) -> Dict[str, Any]:
        payload: Dict[str, Any] = {
            "model": self.model,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": max_tokens,
            "stream": False,
        }
        if json_mode:
            payload["response_format"] = {"type": "json_object"}
        return payload

    def _should_retry(self, status_code: Optional[int], error: Optional[Exception]) -> bool:
        if error is not None:
            return True  # network error / timeout
        if status_code is None:
            return False
        return status_code == 429 or status_code >= 500

    # ------------------------------------------------------------------ #
    # Sync API
    # ------------------------------------------------------------------ #
    def chat(
        self,
        messages: List[Dict[str, str]],
        temperature: float = 0.3,
        max_tokens: int = 800,
        json_mode: bool = False,
    ) -> Optional[str]:
        """Return the reply text, or None if the call fails after retries."""
        if not self.is_configured:
            logger.warning("LLM is not configured (set LLM_API_KEY / LLM_BASE_URL).")
            return None

        url = f"{self.base_url}/chat/completions"
        attempts = max(0, self.max_retries) + 1

        for attempt in range(attempts):
            try:
                with httpx.Client(timeout=self.timeout) as client:
                    resp = client.post(
                        url,
                        json=self._payload(messages, temperature, max_tokens, json_mode),
                        headers=self._headers(),
                    )
                if resp.status_code >= 400:
                    logger.warning(
                        "LLM request failed: HTTP %s %s",
                        resp.status_code,
                        resp.text[:300],
                    )
                    if self._should_retry(resp.status_code, None) and attempt < attempts - 1:
                        time.sleep(self.backoff * (2**attempt))
                        continue
                    return None
                data = resp.json()
                return (data["choices"][0]["message"]["content"] or "").strip()
            except (httpx.TimeoutException, httpx.HTTPError, ValueError, KeyError) as err:
                logger.warning("LLM request error (attempt %s): %s", attempt + 1, err)
                if attempt < attempts - 1:
                    time.sleep(self.backoff * (2**attempt))
                    continue
                return None
        return None

    # ------------------------------------------------------------------ #
    # Async API
    # ------------------------------------------------------------------ #
    async def achat(
        self,
        messages: List[Dict[str, str]],
        temperature: float = 0.3,
        max_tokens: int = 800,
        json_mode: bool = False,
    ) -> Optional[str]:
        if not self.is_configured:
            logger.warning("LLM is not configured (set LLM_API_KEY / LLM_BASE_URL).")
            return None

        url = f"{self.base_url}/chat/completions"
        attempts = max(0, self.max_retries) + 1

        for attempt in range(attempts):
            try:
                async with httpx.AsyncClient(timeout=self.timeout) as client:
                    resp = await client.post(
                        url,
                        json=self._payload(messages, temperature, max_tokens, json_mode),
                        headers=self._headers(),
                    )
                if resp.status_code >= 400:
                    logger.warning(
                        "LLM request failed: HTTP %s %s",
                        resp.status_code,
                        resp.text[:300],
                    )
                    if self._should_retry(resp.status_code, None) and attempt < attempts - 1:
                        time.sleep(self.backoff * (2**attempt))
                        continue
                    return None
                data = resp.json()
                return (data["choices"][0]["message"]["content"] or "").strip()
            except (httpx.TimeoutException, httpx.HTTPError, ValueError, KeyError) as err:
                logger.warning("LLM request error (attempt %s): %s", attempt + 1, err)
                if attempt < attempts - 1:
                    time.sleep(self.backoff * (2**attempt))
                    continue
                return None
        return None

    def chat_json(
        self,
        messages: List[Dict[str, str]],
        temperature: float = 0.2,
        max_tokens: int = 800,
    ) -> Optional[Dict[str, Any]]:
        """Ask for a JSON object. Return None if the reply is not valid JSON."""
        reply = self.chat(
            messages,
            temperature=temperature,
            max_tokens=max_tokens,
            json_mode=True,
        )
        if not reply:
            return None
        text = reply.strip()
        if text.startswith("```"):
            text = text.strip("`")
            if text.lower().startswith("json"):
                text = text[4:]
        start, end = text.find("{"), text.rfind("}")
        if start == -1 or end == -1 or end <= start:
            return None
        try:
            parsed = json.loads(text[start : end + 1])
        except json.JSONDecodeError:
            return None
        return parsed if isinstance(parsed, dict) else None
