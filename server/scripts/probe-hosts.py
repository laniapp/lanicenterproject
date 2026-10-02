import urllib.request

for host in ["lanicenter.com", "m.lanicenter.com", "download.lanicenter.com", "app.lanicenter.com"]:
    req = urllib.request.Request("http://127.0.0.1:3010/", method="HEAD")
    req.add_header("Host", host)
    req.add_header("Sec-CH-UA-Mobile", "?1")
    req.add_header("Sec-CH-UA-Platform", '"Android"')
    req.add_header(
        "User-Agent",
        "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 Mobile Safari/537.36",
    )
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            interesting = {
                k: r.headers[k]
                for k in [
                    "Location",
                    "X-Lani-Device",
                    "X-Lani-Show-Apk",
                    "X-Lani-Surface",
                    "Accept-CH",
                    "Content-Type",
                ]
                if r.headers.get(k)
            }
            print(host, r.status, interesting)
    except Exception as e:
        code = getattr(e, "code", None)
        headers = dict(getattr(e, "headers", {}) or {})
        body = b""
        try:
            body = e.read()[:120]
        except Exception:
            pass
        print(host, "ERR", code, {k: headers.get(k) for k in ["Location", "X-Lani-Device", "X-Lani-Show-Apk", "Server"]}, body)
