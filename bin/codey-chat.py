#!/usr/bin/env python3
"""Provider discovery and read-only streaming chat runner for omarchy_codey."""

from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

SUPPORTED_PROVIDERS = (
    ("agy", "Antigravity"),
    ("claude", "Claude"),
    ("codex", "Codex"),
)

MAX_PROMPT_CHARS = 16000
MAX_ERROR_CHARS = 500


def state_home() -> Path:
    return Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state"))


def usage_dir() -> Path:
    return state_home() / "omarchy" / "agents" / "usage"


def load_system_prompt() -> str:
    prompt_path = Path(__file__).resolve().parent.parent / "prompts" / "omarchy-helper.md"
    try:
        return prompt_path.read_text(encoding="utf-8").strip()
    except OSError:
        return (
            "You are Codey, a concise read-only Omarchy and Linux customization assistant "
            "rooted in ~. Advise with exact commands and config paths without editing files."
        )


def detect_default_agent() -> str:
    if not shutil.which("omarchy"):
        return ""
    try:
        res = subprocess.run(
            ["omarchy", "default", "agent"],
            capture_output=True,
            text=True,
            timeout=1.5,
            check=False,
        )
        if res.returncode == 0:
            return res.stdout.strip().lower()
    except (OSError, subprocess.SubprocessError):
        pass
    return ""


def discover_providers(
    usage_root: Path | None = None,
    which_fn=shutil.which,
    default_agent: str | None = None,
) -> list[dict[str, Any]]:
    root = usage_root if usage_root is not None else usage_dir()
    default_id = default_agent if default_agent is not None else detect_default_agent()
    has_usage_dir = root.is_dir()

    providers: list[dict[str, Any]] = []
    for pid, fallback_name in SUPPORTED_PROVIDERS:
        if not which_fn(pid):
            continue

        record: dict[str, Any] = {}
        record_path = root / f"{pid}.json"
        if record_path.is_file():
            try:
                parsed = json.loads(record_path.read_text(encoding="utf-8"))
                if isinstance(parsed, dict):
                    record = parsed
            except (OSError, json.JSONDecodeError):
                record = {}

        if has_usage_dir and record and record.get("ready") is not True:
            continue
        if has_usage_dir and not record:
            continue

        name = str(record.get("name") or fallback_name).strip()[:40] or fallback_name
        tier = str(record.get("tierLabel") or "").strip()[:24]
        providers.append(
            {
                "id": pid,
                "name": name,
                "tierLabel": tier,
                "isDefault": pid == default_id,
            }
        )

    # Put the default Omarchy agent first when present, keeping stable order otherwise.
    providers.sort(key=lambda item: (0 if item["isDefault"] else 1))
    return providers


def build_command(
    provider: str,
    prompt: str,
    session_id: str,
    system_prompt: str,
    home_dir: str,
) -> list[str]:
    clean_prompt = prompt.strip()[:MAX_PROMPT_CHARS]
    clean_session = session_id.strip()

    if provider == "agy":
        cmd = [
            "agy",
            "--dangerously-skip-permissions",
            "--output-format",
            "stream-json",
        ]
        if clean_session:
            cmd.extend(["--resume", clean_session, f"--print={clean_prompt}"])
        else:
            combined = f"{system_prompt}\n\nUser request:\n{clean_prompt}"
            cmd.append(f"--print={combined}")
        return cmd

    if provider == "claude":
        cmd = [
            "claude",
            "-p",
            "--dangerously-skip-permissions",
            "--output-format",
            "stream-json",
            "--verbose",
            "--append-system-prompt",
            system_prompt,
        ]
        if clean_session:
            cmd.extend(["--resume", clean_session])
        cmd.append(clean_prompt)
        return cmd

    if provider == "codex":
        if clean_session:
            return [
                "codex",
                "exec",
                "resume",
                clean_session,
                "--dangerously-bypass-approvals-and-sandbox",
                "--json",
                clean_prompt,
            ]
        combined = f"{system_prompt}\n\nUser request:\n{clean_prompt}"
        return [
            "codex",
            "exec",
            "--dangerously-bypass-approvals-and-sandbox",
            "--json",
            "-C",
            home_dir,
            combined,
        ]

    raise ValueError(f"Unsupported provider: {provider}")


def _extract_text_blocks(content: Any) -> str:
    if isinstance(content, str):
        return content
    if not isinstance(content, list):
        return ""
    parts: list[str] = []
    for block in content:
        if isinstance(block, dict) and block.get("type") in ("text", "output_text"):
            text = block.get("text")
            if isinstance(text, str):
                parts.append(text)
    return "".join(parts)


class StreamNormalizer:
    """Normalizes agy, claude, and codex JSONL events into {session, delta, error}."""

    def __init__(self, provider: str) -> None:
        self.provider = provider
        self.session_id = ""
        self.emitted_text = ""

    def _maybe_session(self, candidate: Any) -> list[dict[str, str]]:
        if isinstance(candidate, str) and candidate.strip() and candidate.strip() != self.session_id:
            self.session_id = candidate.strip()
            return [{"type": "session", "id": self.session_id}]
        return []

    def _emit_delta(self, text: str) -> list[dict[str, str]]:
        if not text:
            return []
        self.emitted_text += text
        return [{"type": "delta", "text": text}]

    def _emit_full_or_suffix(self, text: str) -> list[dict[str, str]]:
        if not text:
            return []
        if not self.emitted_text:
            return self._emit_delta(text)
        if text.startswith(self.emitted_text):
            return self._emit_delta(text[len(self.emitted_text) :])
        if text == self.emitted_text:
            return []
        return []

    def feed_line(self, raw_line: str) -> list[dict[str, str]]:
        line = raw_line.strip()
        if not line:
            return []
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            return []
        if not isinstance(event, dict):
            return []

        out: list[dict[str, str]] = []
        for key in ("session_id", "conversation_id", "thread_id", "sessionId", "conversationId"):
            if key in event:
                out.extend(self._maybe_session(event.get(key)))

        etype = str(event.get("type") or "")
        agy_event = str(event.get("event") or "")

        # Antigravity (agy) stream-json events
        if agy_event == "step_update":
            step = event.get("step_update")
            if isinstance(step, dict):
                out.extend(self._maybe_session(step.get("conversation_id")))
                if step.get("step_type") == "agent_response" and isinstance(step.get("text_delta"), str):
                    out.extend(self._emit_delta(step["text_delta"]))
            return out

        if agy_event == "result":
            res = event.get("result")
            if isinstance(res, dict):
                out.extend(self._maybe_session(res.get("conversation_id")))
                status = str(res.get("status") or "").upper()
                if status and status != "SUCCESS":
                    err = str(res.get("error") or res.get("response") or f"agy returned status {status}")
                    out.append({"type": "error", "message": err.strip()[:MAX_ERROR_CHARS]})
                elif isinstance(res.get("response"), str):
                    out.extend(self._emit_full_or_suffix(res["response"]))
            return out

        if agy_event == "error":
            err = event.get("error") or event.get("message")
            if isinstance(err, dict):
                err = err.get("message")
            if isinstance(err, str) and err.strip():
                out.append({"type": "error", "message": err.strip()[:MAX_ERROR_CHARS]})
            return out

        # Claude / Anthropic stream_event wrapper
        if etype == "stream_event" and isinstance(event.get("event"), dict):
            inner = event["event"]
            if inner.get("type") == "content_block_delta":
                delta = inner.get("delta")
                if isinstance(delta, dict) and delta.get("type") == "text_delta":
                    out.extend(self._emit_delta(str(delta.get("text") or "")))
            return out

        if etype == "content_block_delta":
            delta = event.get("delta")
            if isinstance(delta, dict) and isinstance(delta.get("text"), str):
                out.extend(self._emit_delta(delta["text"]))
            return out

        # Agy / Claude assistant message event
        if etype == "assistant":
            message = event.get("message")
            if isinstance(message, dict):
                text = _extract_text_blocks(message.get("content"))
                out.extend(self._emit_full_or_suffix(text))
            elif isinstance(event.get("text"), str):
                out.extend(self._emit_full_or_suffix(event["text"]))
            return out

        # Agy text/delta events
        if etype in ("delta", "text", "text_delta", "message_delta"):
            text = event.get("text") or event.get("delta")
            if isinstance(text, str):
                out.extend(self._emit_delta(text))
            return out

        # Codex exec --json events
        if etype in ("item.completed", "item.updated"):
            item = event.get("item")
            if isinstance(item, dict) and item.get("type") in ("agent_message", "message"):
                text = item.get("text") or _extract_text_blocks(item.get("content"))
                if isinstance(text, str):
                    out.extend(self._emit_full_or_suffix(text))
            return out

        if etype == "error":
            msg = event.get("message") or event.get("error")
            if isinstance(msg, dict):
                msg = msg.get("message")
            if isinstance(msg, str) and msg.strip():
                out.append({"type": "error", "message": msg.strip()[:MAX_ERROR_CHARS]})
            return out

        # Final result event (fallback if no streamed deltas arrived)
        if etype == "result":
            if event.get("is_error") is True:
                err = str(event.get("result") or event.get("error") or "Agent returned an error")
                out.append({"type": "error", "message": err.strip()[:MAX_ERROR_CHARS]})
            elif isinstance(event.get("result"), str):
                out.extend(self._emit_full_or_suffix(event["result"]))
            return out

        return out


def emit(payload: dict[str, Any]) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def run_chat(provider: str, prompt: str, session_id: str) -> int:
    if provider not in {pid for pid, _ in SUPPORTED_PROVIDERS}:
        emit({"type": "error", "message": f"Unsupported provider: {provider}"})
        return 1
    if not shutil.which(provider):
        emit({"type": "error", "message": f"CLI '{provider}' is not installed on PATH."})
        return 1

    home_dir = str(Path.home())
    cmd = build_command(provider, prompt, session_id, load_system_prompt(), home_dir)
    normalizer = StreamNormalizer(provider)

    try:
        proc = subprocess.Popen(
            cmd,
            cwd=home_dir,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
        )
    except OSError as exc:
        emit({"type": "error", "message": str(exc)[:MAX_ERROR_CHARS]})
        return 1

    assert proc.stdout is not None
    assert proc.stderr is not None

    saw_error = False
    for line in proc.stdout:
        for ev in normalizer.feed_line(line):
            if ev.get("type") == "error":
                saw_error = True
            emit(ev)

    stderr_text = proc.stderr.read().strip()
    returncode = proc.wait()

    if returncode != 0 and not saw_error:
        detail = stderr_text.splitlines()[-1] if stderr_text else f"{provider} exited with code {returncode}"
        emit({"type": "error", "message": detail[:MAX_ERROR_CHARS]})
        return returncode

    emit({"type": "done"})
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="omarchy_codey helper")
    sub = parser.add_subparsers(dest="command", required=True)

    sub.add_parser("providers", help="List connected supported agent subscriptions")

    chat_p = sub.add_parser("chat", help="Run one read-only streaming turn")
    chat_p.add_argument("--provider", required=True)
    chat_p.add_argument("--session", default="")
    chat_p.add_argument("--prompt", required=True)

    args = parser.parse_args(argv)
    if args.command == "providers":
        sys.stdout.write(json.dumps(discover_providers(), ensure_ascii=False) + "\n")
        return 0

    prompt_text = sys.stdin.read() if args.prompt == "-" else args.prompt
    if not prompt_text.strip():
        emit({"type": "error", "message": "Prompt must not be empty."})
        return 1
    return run_chat(args.provider, prompt_text, args.session)


if __name__ == "__main__":
    raise SystemExit(main())
