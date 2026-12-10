#!/usr/bin/env python3
"""같은 Wi-Fi 교실용 서버.

- 게임 웹 파일(docs/)을 http로 제공하고
- Supabase Realtime과 같은 Phoenix 채널 프로토콜로 방 메시지를 중계합니다.
  (Supabase 무료 한도와 인터넷이 필요 없음)

사용법 (선생님 PC):
  pip install aiohttp
  python tools/lan_server.py
  -> 출력된 주소(예: http://192.168.0.12:8080)를 학생들에게 알려 주세요.
"""
import asyncio
import json
import mimetypes
import os
import socket

from aiohttp import WSMsgType, web

PORT = int(os.environ.get("PORT", "8080"))
DOCS_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "docs"))

mimetypes.add_type("application/wasm", ".wasm")

# 채널 토픽 -> 참가한 소켓 집합
channels: dict[str, set[web.WebSocketResponse]] = {}
# 소켓 -> 참가한 토픽 집합
joined: dict[web.WebSocketResponse, set[str]] = {}


def _send(ws: web.WebSocketResponse, obj: dict) -> None:
    if not ws.closed:
        asyncio.ensure_future(ws.send_str(json.dumps(obj)))


def _leave(ws: web.WebSocketResponse, topic: str) -> None:
    members = channels.get(topic)
    if members:
        members.discard(ws)
        if not members:
            channels.pop(topic, None)
    if ws in joined:
        joined[ws].discard(topic)


async def realtime(request: web.Request) -> web.WebSocketResponse:
    ws = web.WebSocketResponse(heartbeat=30)
    await ws.prepare(request)
    joined[ws] = set()
    try:
        async for msg in ws:
            if msg.type != WSMsgType.TEXT:
                continue
            try:
                data = json.loads(msg.data)
            except json.JSONDecodeError:
                continue
            topic = data.get("topic", "")
            event = data.get("event", "")
            ref = data.get("ref")
            join_ref = data.get("join_ref", ref)

            if topic == "phoenix" and event == "heartbeat":
                _send(ws, {"topic": "phoenix", "event": "phx_reply", "payload": {"status": "ok", "response": {}}, "ref": ref})
            elif event == "phx_join":
                channels.setdefault(topic, set()).add(ws)
                joined[ws].add(topic)
                _send(ws, {"topic": topic, "event": "phx_reply", "payload": {"status": "ok", "response": {}}, "ref": join_ref})
            elif event == "phx_leave":
                _leave(ws, topic)
            elif event == "broadcast":
                # 보낸 사람을 뺀 같은 채널 참가자에게 그대로 전달 (클라이언트가 self:false 사용)
                for other in list(channels.get(topic, ())):
                    if other is not ws:
                        _send(other, {"topic": topic, "event": "broadcast", "payload": data.get("payload", {}), "ref": None})
    finally:
        for topic in list(joined.get(ws, ())):
            _leave(ws, topic)
        joined.pop(ws, None)
    return ws


def lan_ip() -> str:
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("8.8.8.8", 80))
        ip = s.getsockname()[0]
        s.close()
        return ip
    except OSError:
        return "127.0.0.1"


def main() -> None:
    if not os.path.isdir(DOCS_DIR):
        raise SystemExit(f"docs 폴더를 찾을 수 없습니다: {DOCS_DIR}")
    app = web.Application()
    app.router.add_get("/realtime/v1/websocket", realtime)
    app.router.add_get("/", lambda r: web.FileResponse(os.path.join(DOCS_DIR, "index.html")))
    app.router.add_static("/", DOCS_DIR, show_index=False)
    print(f"\n교실 서버 실행 중. 학생들은 아래 주소로 접속하세요:\n  http://{lan_ip()}:{PORT}\n(종료: Ctrl+C)\n")
    web.run_app(app, host="0.0.0.0", port=PORT, print=None)


if __name__ == "__main__":
    main()
