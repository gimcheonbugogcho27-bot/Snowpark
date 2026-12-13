// 관전/중계 신호 전달용 작은 프록시 (Render 웹 서비스)
// 학교 네트워크가 게임 프로그램의 Supabase 직접 요청(HTTPS)만 403으로 막는 경우를 우회합니다.
// /sig/... 요청을 Supabase의 snow_park_signal 테이블로만 그대로 전달합니다. (다른 테이블·경로는 막음)
const http = require("http");

const SUPABASE_URL = "https://poebpikxbnzvbzrccvzt.supabase.co";
const KEY = "sb_publishable_bpbcOBeUWq_aW8pKCRit4Q_KMhUb9mL"; // 공개(publishable) 키
const TABLE = "/rest/v1/snow_park_signal";
const PREFIX = "/sig";

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on("data", (c) => chunks.push(c));
    req.on("end", () => resolve(Buffer.concat(chunks)));
    req.on("error", reject);
  });
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, "http://x");
  if (url.pathname === "/" || url.pathname === "/health") {
    res.writeHead(200, { "Content-Type": "text/plain" });
    return res.end("ok");
  }
  if (!url.pathname.startsWith(PREFIX + TABLE)) {
    res.writeHead(404, { "Content-Type": "text/plain" });
    return res.end("not found");
  }
  if (!["GET", "POST", "DELETE"].includes(req.method)) {
    res.writeHead(405);
    return res.end();
  }
  try {
    const body = req.method === "POST" ? await readBody(req) : undefined;
    const target = SUPABASE_URL + TABLE + url.search;
    const r = await fetch(target, {
      method: req.method,
      headers: {
        apikey: KEY,
        Authorization: "Bearer " + KEY,
        "Content-Type": "application/json",
        Prefer: "return=minimal",
      },
      body,
    });
    const text = await r.text();
    res.writeHead(r.status, { "Content-Type": "application/json" });
    res.end(text);
  } catch (e) {
    res.writeHead(502, { "Content-Type": "text/plain" });
    res.end("proxy error: " + e.message);
  }
});

const port = process.env.PORT || 10000;
server.listen(port, () => console.log("signal proxy on " + port));
