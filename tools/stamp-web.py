# 웹 빌드(docs/)에 버전 표식을 넣는다. 웹 내보내기 후 한 번 실행한다.
#   python3 tools/stamp-web.py
# - docs/index.html 에 빌드 번호 meta 와 자동 새로고침 스크립트를 넣고
# - docs/version.json 에 같은 빌드 번호를 쓴다.
# 접속 중인 페이지는 60초마다 version.json 을 확인해, 빌드 번호가 다르면 한 번 새로고침한다.
import datetime
import pathlib
import re

BUILD = datetime.datetime.utcnow().strftime("%Y%m%d%H%M%S")
DOCS = pathlib.Path(__file__).resolve().parent.parent / "docs"

SCRIPT = """<!-- snowpark-autoreload -->
<script>
(function () {
  var meta = document.querySelector('meta[name="snowpark-build"]');
  var mine = meta ? meta.getAttribute('content') : '';
  function check() {
    fetch('/version.json', { cache: 'no-store' })
      .then(function (r) { return r.json(); })
      .then(function (d) {
        if (d && d.build && mine && d.build !== mine) {
          var key = 'snowpark-reloaded-' + d.build;
          if (!sessionStorage.getItem(key)) {
            sessionStorage.setItem(key, '1');
            location.reload();
          }
        }
      })
      .catch(function () {});
  }
  check();
  setInterval(check, 60000);
  document.addEventListener('visibilitychange', function () { if (!document.hidden) check(); });
})();
</script>
"""

html_path = DOCS / "index.html"
html = html_path.read_text(encoding="utf-8")
# 이전 표식 제거 후 새로 넣기
html = re.sub(r'<meta name="snowpark-build"[^>]*>\n?', "", html)
html = re.sub(r"<!-- snowpark-autoreload -->.*?</script>\n?", "", html, flags=re.S)
meta = '<meta name="snowpark-build" content="%s">\n' % BUILD
html = html.replace("<head>", "<head>\n" + meta + SCRIPT, 1)
html_path.write_text(html, encoding="utf-8")
(DOCS / "version.json").write_text('{"build": "%s"}\n' % BUILD, encoding="utf-8")
print("stamped build", BUILD)
