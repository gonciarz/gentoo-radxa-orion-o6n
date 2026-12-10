#!/bin/bash
# Copyright 2026 The gentoo-radxa-orion-o6n authors
# SPDX-License-Identifier: GPL-2.0-only
# vpu-test-apps-big: 1440p, 4K and 8K clips of every codec in Showtime, VLC, Firefox and Chromium, without a
# screen (headless mutter, real GPU). Reports the decoder and how many pictures were shown and dropped.
# Run as a normal user: bash tests/vpu-test-apps-big.sh
#   other sizes or codecs: SIZES=3840x2160 CODECS="hevc hevc-10" FPS=60 bash tests/vpu-test-apps-big.sh
# Everything is in /tmp/o6n-fftest; the desktop session and the user's browser profiles are not touched.
# The browsers report through a small web server that only listens on 127.0.0.1.
set -u
export W=/tmp/o6n-fftest
# only one test at a time: a second one spoils the measurements and the session
exec 9> /tmp/o6n-fftest.lock; flock -n 9 || { echo "another app test is running; try again later"; exit 1; }
export SIZES="${SIZES:-2560x1440 3840x2160 7680x4320}" CODECS="${CODECS:-h264 hevc vp9 vp8 av1}" FPS=${FPS:-30} SECS=${SECS:-6}
# TAG=0: clips without colour tags (by default they are tagged BT.709, or BT.601 up to 576 lines)
# CODECS may name 10 and 12-bit clips: hevc-10 h264-10 vp9-10 av1-10 hevc-12 vp9-12 (12-bit must fall back to software)
# and lossless clips hevc-ll vp9-ll: the same pixels in both, so Chromium's HEVC on the VPU (CRHW=1) can be compared
# with its VP9 in software (CRHW=0), as Chromium has no software HEVC decoder:
#   SIZES=1920x1080 CODECS="hevc-ll vp9-ll" APPS=chromium bash tests/vpu-test-apps-big.sh, then the same with CRHW=0
# FFHW=0, CRHW=0, VLCHW=0, GSTHW=0: Firefox, Chromium, VLC or Showtime with software decoding, as a control
# CRHW=auto: Chromium without any decoder option, as a user starts it (CRGPU=1 saves what chrome://gpu says)
# Chromium also reports the CPU time of all its processes while a clip plays (100% = one core of 12).
# With clips of 15 s or more (SECS, or the film scenes from vpu-test-film-prep.sh), every player reports its CPU
# from 5 s after its start to the end of the clip: all its processes, and the compositor (mutter, Xwayland) apart.
# Chromium also saves the last picture of every clip in /tmp/o6n-fftest/pics; after a run with CRHW=0 and one
# with CRHW=1 the two are compared. CRFLAGS: more start options for Chromium
# Firefox runs with a copy of a used profile ($W/home/ff-template), made once by a 90 s start and made again after
# 20 h or a Firefox update: a new profile's first-start work (the update timers' first pass, the jobs 20 s after the
# start) stalls the screen and drops pictures. FFWAIT: seconds Firefox shows the page before the video starts
# (default 5, past its startup work). FFNEW=1: a new profile for every clip instead (then use FFWAIT=60)
# GDBG: GStreamer debug categories for Showtime; GSK: GTK renderer for Showtime (ngl, vulkan; default: leave GSK_RENDERER unset)
export CRHW=${CRHW:-1} CRFLAGS="${CRFLAGS:-}" CHROMIUM="${CHROMIUM:-$(command -v ungoogled-chromium-beta ungoogled-chromium chromium chromium-browser | head -1)}"
export FFHW=${FFHW:-1} VLCHW=${VLCHW:-1} GSTHW=${GSTHW:-1} GDBG="${GDBG:-GST_ELEMENT_FACTORY:4,basesink:5}" GSK=${GSK:-ngl} FFWAIT=${FFWAIT:-5} FFNEW=${FFNEW:-0} PORT=18472 APPS="${APPS:-showtime vlc firefox${CHROMIUM:+ chromium}}"
mkdir -p $W/{run,home,big,logs-big,pics}; chmod 700 $W/run; rm -f $W/logs-big/* $W/run/.mutter-Xwaylandauth.*

# PRESET="file file ...": play these existing files in $W/big instead of making clips
CLIPS="${PRESET:-}"
[ -n "$CLIPS" ] || for s in $SIZES; do for c in $CODECS; do
  [ $c = vp8 ] && [ ${s%x*} -gt 4096 ] && continue      # the hardware stops at 4096x4096
  x=""; [ $SECS = 6 ] || x=-${SECS}s
  case $c in h264*|hevc*) f=$c-$s-$FPS$x.mp4 ;; *) f=$c-$s-$FPS$x.webm ;; esac
  pf=yuv420p; pr=""; case $c in *-10) pf=yuv420p10le ;; *-12) pf=yuv420p12le ;; esac
  [ ${c%-1?} = vp9 ] && [ $pf != yuv420p ] && pr="-profile:v 2"
  # colour tags as real encoders write them: BT.709 above 576 lines, BT.601 (SMPTE 170M) below; TAG=0: untagged
  cs=""; [ "${TAG:-1}" = 1 ] && { cs=bt709; [ ${s#*x} -le 576 ] && cs=smpte170m; }
  tag=""; [ -n "$cs" ] && tag="-vf scale=out_color_matrix=$cs:out_range=tv,setparams=range=tv:colorspace=$cs:color_primaries=$cs:color_trc=$cs"
  have=$(ffprobe -v error -select_streams v:0 -show_entries stream=color_space -of csv=p=0 $W/big/$f 2>/dev/null)
  if [ ! -s $W/big/$f ] || [ "$have" != "${cs:-unknown}" ]; then
    case ${c%-1?} in
      hevc-ll) o="-c:v libx265 -preset ultrafast -x265-params log-level=none:lossless=1:keyint=60 -tag:v hvc1 -movflags +faststart" ;;
      vp9-ll) o="-c:v libvpx-vp9 -deadline realtime -cpu-used 8 -row-mt 1 -lossless 1 -g 60" ;;
      h264) o="-c:v libx264 -preset ultrafast -crf 24 -g 60 -movflags +faststart" ;;
      hevc) o="-c:v libx265 -preset ultrafast -crf 26 -x265-params log-level=none:keyint=60 -tag:v hvc1 -movflags +faststart" ;;
      vp9)  o="-c:v libvpx-vp9 -deadline realtime -cpu-used 8 -row-mt 1 -tile-columns 4 -b:v 0 -crf 36 -g 60" ;;
      vp8)  o="-c:v libvpx -deadline realtime -cpu-used 8 -b:v 20M -g 60" ;;
      av1)  o="-c:v libsvtav1 -preset 12 -crf 38 -g 60" ;;
    esac
    ffmpeg -nostdin -loglevel error -y -f lavfi -i testsrc2=s=$s:r=$FPS -t $SECS -pix_fmt $pf $tag $o $pr $W/big/$f 2>/dev/null || { echo "encoding $f failed"; rm -f $W/big/$f; continue; }
  fi
  CLIPS="$CLIPS $f"
done; done
export CLIPS
echo "clips: $(du -sh $W/big | cut -f1)"

cat > $W/server.py <<'EOP'
import http.server, os, sys, urllib.parse
W = os.environ["W"]
PAGE = """<!doctype html><title>t</title><body style="margin:0;background:#000">
<video id=v muted autoplay width=1280></video><script>
const a=new URLSearchParams(location.search), f=a.get('f'), b=a.get('b')||'', wait=+a.get('wait')||0, v=document.getElementById('v'); let done=false, drops=[], last=0;
setInterval(()=>{ const q=v.getVideoPlaybackQuality(); if(q.droppedVideoFrames>last){ drops.push((q.droppedVideoFrames-last)+' before '+v.currentTime.toFixed(1)+' s'); last=q.droppedVideoFrames; } },100);
function rep(why){ if(done) return; done=true; const q=v.getVideoPlaybackQuality();
 fetch('/report?'+new URLSearchParams({f,b,why,t:v.currentTime.toFixed(2),drops:drops.join('; '),total:q.totalVideoFrames,dropped:q.droppedVideoFrames,
 w:v.videoWidth,h:v.videoHeight,err:v.error?v.error.code+' '+v.error.message:'',start:(s0?(s0-t0).toFixed(0):'-'),wall:(performance.now()-(s0||t0)).toFixed(0)})); }
let t0=performance.now(), s0=0;
v.addEventListener('playing',()=>{ if(!s0) s0=performance.now(); }); v.addEventListener('ended',()=>rep('ended')); v.addEventListener('error',()=>rep('error'));
setTimeout(()=>{ t0=performance.now(); setTimeout(()=>rep('timeout'),SECS_MS+16000); v.src='/clip/'+f; }, wait*1000);
</script>"""


class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def send(self, code, ctype, body, extra=()):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        for k, x in extra:
            self.send_header(k, x)
        self.end_headers()
        try:
            self.wfile.write(body)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        if u.path == "/play":
            self.send(200, "text/html", PAGE.replace("SECS_MS", str(int(os.environ["SECS"]) * 1000)).encode())
        elif u.path == "/report":
            q = {k: x[0] for k, x in urllib.parse.parse_qs(u.query).items()}
            with open(f"{W}/logs-big/result-{'cr-' if q.get('b') == 'cr' else ''}{os.path.basename(q['f'])}", "w") as o:
                o.write(f"{q['why']}, {q['w']}x{q['h']}, start after {q['start']} ms, played {q['t']} s in {int(q['wall']) / 1000:.1f} s, "
                        f"pictures {q['total']}, dropped {q['dropped']}" + (f" ({q['drops']})" if q.get('drops') else "") + (f", error {q['err']}" if q.get('err') else ""))
            self.send(200, "text/plain", b"ok")
        elif u.path.startswith("/clip/"):
            p = f"{W}/big/{os.path.basename(u.path)}"
            if not os.path.isfile(p):
                return self.send(404, "text/plain", b"")
            d = open(p, "rb").read()
            ct = "video/mp4" if p.endswith("mp4") else "video/webm"
            r = self.headers.get("Range")
            if r and r.startswith("bytes="):
                a, _, b = r[6:].partition("-")
                a = int(a or 0)
                b = min(int(b) if b else len(d) - 1, len(d) - 1)
                self.send(206, ct, d[a:b + 1], [("Accept-Ranges", "bytes"), ("Content-Range", f"bytes {a}-{b}/{len(d)}")])
            else:
                self.send(200, ct, d, [("Accept-Ranges", "bytes")])
        else:
            self.send(404, "text/plain", b"")


http.server.ThreadingHTTPServer(("127.0.0.1", int(os.environ["PORT"])), H).serve_forever()
EOP

# Chromium through its DevTools interface (a small WebSocket client, so nothing extra has to be installed):
# which decoder it really uses, and the last picture as a PNG
cat > $W/chromium.py <<'EOP'
import base64, json, os, shlex, shutil, signal, socket, struct, subprocess, sys, time, urllib.request
W, f, secs, port = os.environ["W"], sys.argv[1], int(os.environ["SECS"]), 18473
mode = os.environ["CRHW"]
hw = mode != "0"
prof, log = f"{W}/home/prof-cr", f"{W}/logs-big/cr-{f}"
shutil.rmtree(prof, ignore_errors=True)
cmd = [os.environ["CHROMIUM"], f"--user-data-dir={prof}", "--no-first-run", "--no-default-browser-check", "--password-store=basic",
       "--disable-background-networking", "--ozone-platform=wayland", "--autoplay-policy=no-user-gesture-required", "--window-size=1600,1000",
       f"--remote-debugging-port={port}", "--enable-logging=stderr", "--vmodule=*v4l2*=2,*video_decoder_pipeline*=2,*gpu_video*=2"]
# CRHW=1: hardware decoding switched on, 0: switched off, auto: no option (Chromium's own default)
cmd += {"0": ["--disable-accelerated-video-decode"], "auto": []}.get(mode, ["--enable-features=AcceleratedVideoDecoder"])
cmd += shlex.split(os.environ["CRFLAGS"]) + ["about:blank"]
p = subprocess.Popen(cmd, stdout=open(log + ".err", "w"), stderr=subprocess.STDOUT, start_new_session=True)
props, events, nr = {}, [], 0


def cpu_ticks():
    """CPU time of all Chromium processes (its own session), GPU process apart: (all, gpu) in clock ticks"""
    total = gpu = 0
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        try:
            st = open(f"/proc/{d}/stat").read().rsplit(")", 1)[1].split()
            if int(st[3]) != p.pid:
                continue
            t = int(st[11]) + int(st[12])
            total += t
            if b"--type=gpu-process" in open(f"/proc/{d}/cmdline", "rb").read():
                gpu += t
        except (OSError, IndexError, ValueError):
            pass
    return total, gpu


def connect():
    for _ in range(100):
        try:
            t = json.load(urllib.request.urlopen(f"http://127.0.0.1:{port}/json/list", timeout=2))
            return next(x for x in t if x["type"] == "page")["webSocketDebuggerUrl"]
        except (OSError, StopIteration):
            time.sleep(0.2)
    sys.exit("Chromium did not start")


def recv_exact(n):
    d = b""
    while len(d) < n:
        x = s.recv(n - len(d))
        if not x:
            raise ConnectionError("Chromium closed the connection")
        d += x
    return d


def send(method, **params):
    global nr
    nr += 1
    d = json.dumps({"id": nr, "method": method, "params": params}).encode()
    m = os.urandom(4)
    h = struct.pack("!BB", 0x81, 0x80 | len(d)) if len(d) < 126 else struct.pack("!BBH", 0x81, 0x80 | 126, len(d))
    s.sendall(h + m + bytes(c ^ m[i % 4] for i, c in enumerate(d)))
    return nr


def message():
    d = b""
    while True:
        a, n = recv_exact(2)
        n &= 127
        n = struct.unpack("!H", recv_exact(2))[0] if n == 126 else struct.unpack("!Q", recv_exact(8))[0] if n == 127 else n
        x = recv_exact(n)
        if a & 15 < 3:
            d += x
            if a & 128:
                return json.loads(d)


def handle(m):
    q = m.get("params", {})
    if m.get("method") == "Media.playerPropertiesChanged":
        for x in q["properties"]:
            props[x["name"]] = x["value"]
    elif m.get("method") in ("Media.playerMessagesLogged", "Media.playerErrorsRaised"):
        events.append(json.dumps(q.get("messages") or q.get("errors")))


def call(method, **params):
    i = send(method, **params)
    while True:
        m = message()
        handle(m)
        if m.get("id") == i:
            return m.get("result", {})


def js(x):
    return call("Runtime.evaluate", expression=x, returnByValue=True, awaitPromise=True).get("result", {}).get("value")


try:
    url = connect()
    s = socket.create_connection(("127.0.0.1", port), timeout=secs + 40)
    s.sendall((f"GET {url.split(str(port), 1)[1]} HTTP/1.1\r\nHost: 127.0.0.1:{port}\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
               f"Sec-WebSocket-Key: {base64.b64encode(os.urandom(16)).decode()}\r\nSec-WebSocket-Version: 13\r\n\r\n").encode())
    h = b""
    while not h.endswith(b"\r\n\r\n"):
        h += recv_exact(1)
    call("Media.enable")
    call("Page.navigate", url=f"http://127.0.0.1:{os.environ['PORT']}/play?b=cr&f={f}")
    c0, t0 = cpu_ticks(), time.time()
    end = t0 + secs + 24
    while time.time() < end and not os.path.exists(f"{W}/logs-big/result-cr-{f}"):
        time.sleep(0.5)
        js("1")      # collects the events that came in meanwhile
    c1, t1 = cpu_ticks(), time.time()
    hz = os.sysconf("SC_CLK_TCK") * (t1 - t0) / 100      # ticks per percent of one core
    cpu = f"CPU {(c1[0] - c0[0]) / hz:.0f}% of one core (GPU process {(c1[1] - c0[1]) / hz:.0f}%)"
    png = js("(()=>{const v=document.getElementById('v'),c=document.createElement('canvas');if(!v||!v.videoWidth)return '';"
             "c.width=v.videoWidth;c.height=v.videoHeight;c.getContext('2d').drawImage(v,0,0);return c.toDataURL('image/png')})()")
    if png:
        open(f"{W}/pics/cr-{'hw' if hw else 'sw'}-{f}.png", "wb").write(base64.b64decode(png.split(",", 1)[1]))
    # the same picture as the compositor draws it on the screen
    shot = call("Page.captureScreenshot", format="png").get("data")
    if png and shot:
        open(f"{W}/pics/cr-{'hw' if hw else 'sw'}-{f}.screen.png", "wb").write(base64.b64decode(shot))
    print(props.get("kVideoDecoderName", "?").strip('"'), "| hardware", props.get("kIsPlatformVideoDecoder", "?"), "|", cpu)
    if os.environ.get("CRGPU"):      # CRGPU=1: what chrome://gpu says, in logs-big/chromium-gpu.txt
        call("Page.navigate", url="chrome://gpu")
        time.sleep(4)
        open(f"{W}/logs-big/chromium-gpu.txt", "w").write(
            js("(function t(n){let o='';for(const c of n.childNodes){if(c.nodeType==3)o+=c.data;else if(c.nodeType==1&&!/^(STYLE|SCRIPT)$/.test(c.tagName))"
               "{o+=t(c.shadowRoot||c);if(/^(LI|TR|DIV|H3|P)$/.test(c.tagName))o+='\\n'}}return o})(document.body)") or "")
except (OSError, ConnectionError) as e:
    print("failed:", e)
finally:
    json.dump({"properties": props, "events": events}, open(log + ".json", "w"), indent=1)
    for g in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(p.pid, g)
            p.wait(5)
        except (ProcessLookupError, subprocess.TimeoutExpired):
            pass
    shutil.rmtree(prof, ignore_errors=True)
EOP

cat > $W/cpu.py <<'EOP'
# CPU of one player between two moments: all processes that carry O6N_CPU=<tag> in their environment, and their
# descendants (Chromium overwrites its environment with its process titles), without the Chromium driver script;
# the compositor (O6N_MUTTER and its children) apart
import os, sys, time
tag, start, end = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
comp, mark = int(os.environ.get("O6N_MUTTER", "0")), f"O6N_CPU={tag}".encode()


def ticks():
    procs = {}
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        try:
            st = open(f"/proc/{d}/stat").read().rsplit(")", 1)[1].split()
            pid = int(d)
            try:
                tagged = mark in open(f"/proc/{d}/environ", "rb").read().split(b"\0")
                driver = b"chromium.py" in open(f"/proc/{d}/cmdline", "rb").read()
            except OSError:
                tagged = driver = False
            procs[pid] = (int(st[1]), int(st[11]) + int(st[12]), tagged, driver)
        except (OSError, IndexError, ValueError):
            pass
    app = cmp = n = 0
    apids, cpids = [], []
    for pid, (ppid, t, tagged, driver) in procs.items():
        if pid == comp or ppid == comp:
            cmp += t
            cpids.append(pid)
            continue
        q, hit = pid, False
        for _ in range(64):
            if q not in procs:
                break
            if procs[q][2]:
                hit = True
                break
            q = procs[q][0]
        if hit and not driver:
            app, n = app + t, n + 1
            apids.append(pid)
    return app, cmp, n, apids, cpids


# perf over the same window: the player's processes, the compositor's, and all CPUs. Each core type has its own
# PMU (here armv8_pmuv3_0 = the big cores, armv8_pmuv3_1 = the small ones), so cycles show where the work ran and
# don't depend on the clock speed. --no-scale: a per-process counter of one core type only runs while the process is on
# such a core, so perf's scaling to the whole time would be wrong. Needs kernel.perf_event_paranoid <= 0.
pmus = sorted(d for d in os.listdir("/sys/bus/event_source/devices") if d.startswith("armv8_pmuv3_"))
pmucpus = {}
for m in pmus:
    cs = set()
    for part in open(f"/sys/bus/event_source/devices/{m}/cpus").read().strip().split(","):
        lo, _, hi = part.partition("-")
        cs.update(range(int(lo), int(hi or lo) + 1))
    pmucpus[m] = cs
events = ",".join(["task-clock"] + [f"{m}/{e}/" for m in pmus for e in ("cycles", "instructions")])
try:
    paranoid = int(open("/proc/sys/kernel/perf_event_paranoid").read())
except OSError:
    paranoid = 9


def busy():
    out = {}
    for line in open("/proc/stat"):
        f = line.split()
        if f[0].startswith("cpu") and f[0] != "cpu":
            v = list(map(int, f[1:9]))
            out[int(f[0][3:])] = sum(v) - v[3] - v[4]
    return out


def perf_start(name, target):
    o = f"{os.environ.get('W', '/tmp')}/logs-big/perf-{tag}-{name}.csv"
    return o, subprocess.Popen(["perf", "stat", "--no-scale", "-x", ",", "-o", o, "-e", events] + target + ["--", "sleep", str(end - start)],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def perf_read(o):
    r = {}
    for line in open(o):
        f = line.strip().split(",")
        if len(f) > 2 and not line.startswith("#"):
            try:
                r[f[2]] = float(f[0])
            except ValueError:
                pass
    return r


import subprocess
time.sleep(start)
a, t0 = ticks(), time.time()
runs = []
if paranoid <= 0:
    app_pids, comp_pids = a[3], a[4]
    b0 = busy()
    if app_pids:
        runs.append(("player", perf_start("player", ["-p", ",".join(map(str, app_pids))])))
    if comp_pids:
        runs.append(("compositor", perf_start("compositor", ["-p", ",".join(map(str, comp_pids))])))
    runs.append(("system", perf_start("system", ["-a"])))
time.sleep(end - start)
b, t1 = ticks(), time.time()
hz, dt = os.sysconf("SC_CLK_TCK"), t1 - t0
if a[2] == 0 or b[2] == 0:
    print("CPU not measured (player not running)")
    sys.exit()
line = f"CPU {(b[0] - a[0]) / hz / dt * 100:.0f}% of one core (compositor {(b[1] - a[1]) / hz / dt * 100:.0f}%)"
if paranoid > 0:
    print(line + f" | perf: not measured, perf_event_paranoid is {paranoid}")
    sys.exit()
b1 = busy()
for _, (o, pr) in runs:
    pr.wait()
parts = []
for name, (o, _) in runs:
    r = perf_read(o)
    cyc = [r.get(f"{m}/cycles/", 0) / 1e9 / dt for m in pmus]
    ins = sum(r.get(f"{m}/instructions/", 0) for m in pmus)
    tot = sum(cyc)
    txt = f"{name}: G cycles/s " + " + ".join(f"{c:.2f}" for c in cyc) + f" = {tot:.2f}, IPC {ins / (tot * 1e9 * dt) if tot else 0:.2f}"
    if name == "system":
        txt += ", busy cores " + " + ".join(f"{sum(b1[c] - b0[c] for c in pmucpus[m]) / hz / dt:.2f}" for m in pmus)
    else:
        tc = r.get('task-clock', 0) / 1000
        txt += f", {tc / dt * 100:.0f}% of one core at {tot * dt / tc if tc else 0:.2f} GHz"
    parts.append(txt)
print(line + " | perf (big + small) " + "; ".join(parts))
EOP

cat > $W/session-big.sh <<'EOS'
#!/bin/bash
L=$W/logs-big
mutter --headless --wayland --wayland-display=o6n-test --virtual-monitor 2560x1440@60 > $L/mutter.log 2>&1 &
M=$!
export O6N_MUTTER=$M
python3 -I $W/server.py > $L/server.log 2>&1 &
S=$!
trap 'kill $M $S 2>/dev/null' EXIT
for i in $(seq 50); do [ -S $XDG_RUNTIME_DIR/o6n-test ] && break; sleep 0.2; done
[ -S $XDG_RUNTIME_DIR/o6n-test ] || { echo "mutter did not start:"; tail -5 $L/mutter.log; exit 1; }
export WAYLAND_DISPLAY=o6n-test MOZ_ENABLE_WAYLAND=1 GDK_BACKEND=wayland
# VLC 3 shows its picture through X11 (XWayland); mutter says in its log which display it offers
for i in $(seq 25); do X=$(grep -oE 'public X11 display :[0-9]+' $L/mutter.log | grep -oE ':[0-9]+' | head -1); [ -n "$X" ] && break; sleep 0.2; done
XA=$(ls -t $XDG_RUNTIME_DIR/.mutter-Xwaylandauth.* 2>/dev/null | head -1)   # the newest: old sessions leave theirs behind
has() { case " $APPS " in *" $1 "*) return 0 ;; esac; return 1; }
# CPU of one player (tag) from 5 s after its start to the end of the clip; only for clips of 15 s or more
# CPU window from 5 s after the video starts ($2 s after the player, default 0) to the end of the clip, at most SECS
cpuw() { local o=${2:-0} e=$SECS d; rm -f $L/cpu-$1; d=$(ffprobe -v error -show_entries format=duration -of csv=p=0 $W/big/${1#*-} 2>/dev/null); d=${d%.*}; [ -n "$d" ] && [ "$d" -lt $e ] && e=$d
  [ $e -ge 15 ] && { python3 -I $W/cpu.py $1 $((o+5)) $((o+e)) > $L/cpu-$1 2>&1 & }; return 0; }

# Firefox profiles: the test's prefs; a used profile as the template; a fresh copy of it for every clip
ffprefs() { cat > "$1/user.js" <<'EOP'
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.aboutwelcome.enabled", false);
user_pref("datareporting.policy.dataSubmissionEnabled", false);
user_pref("toolkit.telemetry.enabled", false);
user_pref("app.normandy.enabled", false);
user_pref("app.update.enabled", false);
user_pref("network.captive-portal-service.enabled", false);
user_pref("network.connectivity-service.enabled", false);
user_pref("media.autoplay.default", 0);
EOP
}
fftemplate() {
  local T=$W/home/ff-template v; v=$(firefox --version 2>/dev/null)
  [ -f $T/.o6n-ready ] && [ "$(cat $T/.o6n-ready)" = "$v" ] && [ -n "$(find $T/.o6n-ready -mmin -1200)" ] &&
    { echo "a copy of the used profile made $(date -r $T/.o6n-ready '+%F %R'), $v" > $L/ff-profile; return 0; }
  rm -rf $T; mkdir -p $T; ffprefs $T
  timeout -k 5 90 firefox -no-remote -profile $T about:blank > $L/ff-template.err 2>&1
  rm -rf $T/lock $T/.parentlock $T/sessionstore.jsonlz4 $T/sessionstore-backups $T/cache2
  echo "$v" > $T/.o6n-ready
  echo "a copy of the used profile made now (90 s), $v" > $L/ff-profile
}
ffprofile() {
  rm -rf "$1"
  if [ $FFNEW = 1 ]; then mkdir -p "$1"; else cp -a $W/home/ff-template "$1"; rm -f "$1/.o6n-ready"; fi
  ffprefs "$1"
}
if has firefox; then [ $FFNEW = 1 ] && echo "a new profile for every clip" > $L/ff-profile || fftemplate; fi

for f in $CLIPS; do
  [ $GSTHW = 0 ] && export GST_PLUGIN_FEATURE_RANK=v4l2h264dec:0,v4l2h265dec:0,v4l2vp9dec:0,v4l2vp8dec:0,v4l2av1dec:0
  gskenv="GSK_RENDERER=$GSK"; [ "$GSK" = default ] && gskenv="-u GSK_RENDERER"
  has showtime && cpuw showtime-$f && O6N_CPU=showtime-$f GST_DEBUG_NO_COLOR=1 GST_DEBUG="$GDBG" GST_DEBUG_FILE=$L/showtime-$f.gst \
    env $gskenv timeout -k 5 $((SECS+6)) showtime $W/big/$f > $L/showtime-$f.err 2>&1
  # the clip stops on its last picture, then VLC is asked for its own counters
  has vlc && { cpuw vlc-$f; (sleep $((SECS+4)); echo stats; sleep 1; echo quit) | O6N_CPU=vlc-$f DISPLAY=$X XAUTHORITY=$XA timeout -k 5 $((SECS+14)) \
    vlc -I rc --rc-fake-tty -A dummy --no-audio --no-osd --no-video-title-show --play-and-pause -vv $([ $VLCHW = 0 ] && echo --avcodec-hw=none) $W/big/$f > $L/vlc-$f.log 2>&1; echo "exit $?" >> $L/vlc-$f.log; }
  has chromium && { cpuw cr-$f; O6N_CPU=cr-$f timeout -k 5 $((SECS+60)) python3 -I $W/chromium.py $f > $L/cr-$f.txt 2>&1; }
  has firefox || continue
  P=$W/home/prof-big; ffprofile "$P"
  [ $FFHW = 0 ] && echo 'user_pref("media.hardware-video-decoding.enabled", false);' >> "$P/user.js"
  cpuw ff-$f $FFWAIT
  O6N_CPU=ff-$f MOZ_LOG="timestamp,FFmpegVideo:5,Dmabuf:4" MOZ_LOG_FILE=$L/ff-$f timeout -k 5 $((SECS+26+FFWAIT)) firefox -no-remote -profile "$P" "http://127.0.0.1:$PORT/play?f=$f&wait=$FFWAIT" > $L/ff-$f.err 2>&1 &
  F=$!
  for i in $(seq $(((SECS+24+FFWAIT)*5))); do [ -s $L/result-$f ] && break; kill -0 $F 2>/dev/null || break; sleep 0.2; done
  sleep 0.5; kill $F 2>/dev/null; wait $F 2>/dev/null
done
rm -rf $W/home/prof-big
EOS
chmod +x $W/session-big.sh
env -u WAYLAND_DISPLAY -u DISPLAY -u DBUS_SESSION_BUS_ADDRESS HOME=$W/home XDG_RUNTIME_DIR=$W/run \
  XDG_CONFIG_HOME=$W/home/.config XDG_CACHE_HOME=$W/home/.cache XDG_DATA_HOME=$W/home/.local/share \
  GSETTINGS_BACKEND=memory dbus-run-session -- $W/session-big.sh > $W/logs-big/session.log 2>&1

L=$W/logs-big
grep -E "did not start" -A5 $L/session.log
echo "every clip has $((FPS*SECS)) pictures"
[[ " $APPS " == *" showtime "* ]] && echo "== Showtime" && for f in $CLIPS; do g=$L/showtime-$f.gst
  echo "$f: $(grep -aoE 'creating element "v4l2[a-z0-9]+|creating element "(av|vp|dav1d|openh264)[a-z0-9_]*dec' $g 2>/dev/null | cut -d'"' -f2 | sort -u | tr '\n' ' ')| shown $(grep -ac 'rendering object' $g 2>/dev/null), too late $(grep -ac 'buffer is too late\|dropping' $g 2>/dev/null) | $(cat $L/cpu-showtime-$f 2>/dev/null || echo 'CPU –')"
done
[[ " $APPS " == *" vlc "* ]] && echo "== VLC" && for f in $CLIPS; do g=$L/vlc-$f.log
  echo "$f: $(grep -aoE 'trying V4L2 decoder [a-z0-9_]+' $g | awk '{print $4}' | sort -u | tr '\n' ' ')$(grep -aoE 'using video decoder module "[a-z0-9]+"' $g | cut -d'"' -f2 | sort -u | tr '\n' ' ')| output $(grep -aoE 'using vout display module "[a-z0-9_]+"' $g | cut -d'"' -f2 | tail -1) | $(grep -aE 'frames (displayed|lost)|video decoded' $g | tr -s ' |' ' ' | tr '\n' ',') late messages $(grep -acE 'picture is too late|too late to be displayed' $g), output failures $(grep -ac 'video output creation failed' $g), $(tail -1 $g) | $(cat $L/cpu-vlc-$f 2>/dev/null || echo 'CPU –')"
done
[[ " $APPS " == *" firefox "* ]] && echo "== Firefox ($(cat $L/ff-profile 2>/dev/null), the film $FFWAIT s after the page)" && for f in $CLIPS; do l=$(ls $L/ff-$f.*moz_log 2>/dev/null)
  echo "$f: $(cat $l 2>/dev/null | grep -aoE 'V4L2 codec [a-z0-9_]+' | awk '{print $3}' | sort -u | tr '\n' ' ')hw $(cat $l 2>/dev/null | grep -ac 'IsHardwareAccelerated=true') sw $(cat $l 2>/dev/null | grep -ac 'IsHardwareAccelerated=false') | $(cat $L/result-$f 2>/dev/null || echo 'no report') | Mesa errors $(grep -c 'MESA: error' $L/ff-$f.err), crash $(grep -c AbnormalShutdown $L/ff-$f.err) | $(cat $L/cpu-ff-$f 2>/dev/null || echo 'CPU –')"
done
[[ " $APPS " == *" chromium "* ]] && echo "== Chromium" && for f in $CLIPS; do a=$W/pics/cr-hw-$f b=$W/pics/cr-sw-$f
  # Chromium has no software HEVC: compare lossless HEVC on the VPU with the same pixels as lossless VP9 in software
  case $f in hevc-ll-*) b=$W/pics/cr-sw-$(echo $f | sed 's/^hevc-ll-/vp9-ll-/; s/\.mp4$/.webm/') ;; esac
  echo "$f: $(tail -1 $L/cr-$f.txt) | $(cat $L/result-cr-$f 2>/dev/null || echo 'no report') | GPU process crashes $(grep -c 'GPU process exited unexpectedly' $L/cr-$f.err) | same window as the others: $(cat $L/cpu-cr-$f 2>/dev/null || echo 'CPU –')$(for k in png screen.png; do [ -s $a.$k ] && [ -s $b.$k ] && echo ", last picture ($([ $k = png ] && echo canvas || echo screen)) VPU against software: $(ffmpeg -nostdin -hide_banner -i $a.$k -i $b.$k -lavfi psnr -f null - 2>&1 | grep -oE 'average:[0-9a-z.]+') dB"; done | tr -d '\n')"
done
exit 0
