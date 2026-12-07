import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

MODULE_PATH = Path(__file__).resolve().parent.parent / "bin" / "codey-chat.py"
SPEC = importlib.util.spec_from_file_location("codey_chat", MODULE_PATH)
assert SPEC and SPEC.loader
codey_chat = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(codey_chat)


class CodeyChatTests(unittest.TestCase):
    def test_discover_providers_filters_ready_and_sorts_default_first(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "agy.json").write_text(json.dumps({"id": "agy", "name": "Antigravity", "ready": True, "tierLabel": "Pro"}))
            (root / "claude.json").write_text(json.dumps({"id": "claude", "name": "Claude", "ready": True, "tierLabel": "Pro"}))
            (root / "codex.json").write_text(json.dumps({"id": "codex", "name": "Codex", "ready": False, "tierLabel": "Free"}))

            found = codey_chat.discover_providers(
                usage_root=root,
                which_fn=lambda name: f"/usr/bin/{name}",
                default_agent="claude",
            )
            self.assertEqual([p["id"] for p in found], ["claude", "agy"])
            self.assertTrue(found[0]["isDefault"])
            self.assertEqual(found[1]["tierLabel"], "Pro")

    def test_build_command_uses_non_interactive_execution_flags(self):
        agy_cmd = codey_chat.build_command("agy", "move bar", "", "SYS", "/home/u")
        self.assertIn("--dangerously-skip-permissions", agy_cmd)
        self.assertIn("stream-json", agy_cmd)
        self.assertTrue(any(arg.startswith("--print=") for arg in agy_cmd))

        claude_cmd = codey_chat.build_command("claude", "move bar", "sess-1", "SYS", "/home/u")
        self.assertIn("--dangerously-skip-permissions", claude_cmd)
        self.assertIn("--resume", claude_cmd)
        self.assertIn("sess-1", claude_cmd)

        codex_cmd = codey_chat.build_command("codex", "move bar", "", "SYS", "/home/u")
        self.assertIn("--dangerously-bypass-approvals-and-sandbox", codex_cmd)
        self.assertIn("-C", codex_cmd)

    def test_stream_normalizer_handles_claude_and_codex_without_duplication(self):
        n_claude = codey_chat.StreamNormalizer("claude")
        ev1 = n_claude.feed_line(json.dumps({"type": "system", "session_id": "abc-123"}))
        self.assertEqual(ev1, [{"type": "session", "id": "abc-123"}])
        ev2 = n_claude.feed_line(json.dumps({
            "type": "stream_event",
            "event": {"type": "content_block_delta", "delta": {"type": "text_delta", "text": "Hello "}},
        }))
        self.assertEqual(ev2, [{"type": "delta", "text": "Hello "}])
        ev3 = n_claude.feed_line(json.dumps({"type": "result", "result": "Hello world"}))
        self.assertEqual(ev3, [{"type": "delta", "text": "world"}])

        n_codex = codey_chat.StreamNormalizer("codex")
        ev_c1 = n_codex.feed_line(json.dumps({"type": "thread.started", "thread_id": "th-9"}))
        self.assertEqual(ev_c1, [{"type": "session", "id": "th-9"}])
        ev_c2 = n_codex.feed_line(json.dumps({
            "type": "item.completed",
            "item": {"type": "agent_message", "text": "Use omarchy bar position bottom"},
        }))
        self.assertEqual(ev_c2, [{"type": "delta", "text": "Use omarchy bar position bottom"}])

        n_agy = codey_chat.StreamNormalizer("agy")
        ev_a1 = n_agy.feed_line(json.dumps({"event": "init", "conversation_id": "conv-42"}))
        self.assertEqual(ev_a1, [{"type": "session", "id": "conv-42"}])
        ev_a2 = n_agy.feed_line(json.dumps({
            "event": "step_update",
            "step_update": {"conversation_id": "conv-42", "step_type": "agent_response", "text_delta": "hello!"},
        }))
        self.assertEqual(ev_a2, [{"type": "delta", "text": "hello!"}])
        ev_a3 = n_agy.feed_line(json.dumps({
            "event": "result",
            "result": {"conversation_id": "conv-42", "status": "SUCCESS", "response": "hello!\n"},
        }))
        self.assertEqual(ev_a3, [{"type": "delta", "text": "\n"}])


if __name__ == "__main__":
    unittest.main()
