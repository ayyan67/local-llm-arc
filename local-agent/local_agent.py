"""Call the local Qwen model from any project.  python local_agent.py <command> ...

  status                      which model is loaded, is ComfyUI up, how much RAM is free
  start [--build q4|q3]       start the model server and wait until it answers (q4: start-agent.bat, the default;
                              q3: start-agent-q3.bat, the smaller 3-bit build on trial)
  stop                        stop the model server and give its memory back
  ask   [prompt] [options]    one answer, no tools: the prompt, plus any text files and images, in; text out
  agent [prompt] --in DIR     Hermes working in DIR with file and terminal tools, like `codex exec`

The prompt is the argument, or stdin when it is left out. `ask` and `agent` start the server when it is down, and
use whichever build is already up; --build only matters when they have to start it. Each call says on stderr which
model file answered. The server and ComfyUI both want the whole GPU, so `start` refuses while ComfyUI is up, or while
free RAM is under MIN_FREE_GB, unless --force. A cut-off or empty answer is a failure: exit code 2, nothing written.
Heat: a new job waits while the GPU is at HOT_C or more, until it is back to COOL_C. During a job the card is read
every 15 s, and at PAUSE_C the model server is frozen until it is back to COOL_C, then carries on where it was.
Standard library only.
"""
import argparse, base64, ctypes, io, json, mimetypes, os, re, socket, subprocess, sys, tempfile, threading, time, urllib.error, urllib.request
try:
    from PIL import Image          # only to convert image formats the server cannot read
except ImportError:
    Image = None

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
URL = os.environ.get("LOCAL_AGENT_URL", "http://127.0.0.1:8080")   # set it to try another server, e.g. inferzero on :8090
SERVERS = ("llama-server.exe", "serverz.exe")      # processes measured and heat-paused; only llama-server is started or stopped here
MODEL = "qwen3.6-35b-a3b"         # the alias both launchers give the server; Hermes asks for it by this name
BUILDS = {"q4": "start-agent.bat", "q3": "start-agent-q3.bat"}   # looked for in ROOT, then in ROOT/launchers
MIN_FREE_GB = {"q4": 14, "q3": 8}   # cautious floors; see README.md here before changing them
HERMES = os.path.join(os.environ.get("LOCALAPPDATA", ""), "hermes", "hermes-agent", "bin", "hermes.exe")
AGENT_HOME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "hermes-home")   # Hermes config and sessions for these runs
LOCK = os.path.join(tempfile.gettempdir(), "local_agent_start.lock")
# The Arc driver gives 90 C as the card's maximum. This card idles at 60 to 78 C, so cooling targets under about 76 only add waiting.
HOT_C, PAUSE_C, COOL_C = 84, 88, 78


def free_gb():
    class Mem(ctypes.Structure):
        _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong)] + [(n, ctypes.c_ulonglong) for n in
                    ("total", "avail", "total_page", "avail_page", "total_virtual", "avail_virtual", "avail_ext")]
    m = Mem(length=ctypes.sizeof(Mem))
    ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
    return m.avail / 2**30


def gpu_c():
    """Hottest sensor on any GPU, from the Intel driver's Level Zero library; None where that library is missing."""
    try:
        ze = ctypes.WinDLL("ze_loader.dll")
    except OSError:
        return None
    if ze.zesInit(0) != 0:
        return None

    def handles(fn, *args):
        n = ctypes.c_uint32(0)
        fn(*args, ctypes.byref(n), None)
        arr = (ctypes.c_void_p * n.value)()
        fn(*args, ctypes.byref(n), arr)
        return [ctypes.c_void_p(h) for h in arr]
    temps = []
    for drv in handles(ze.zesDriverGet):
        for dev in handles(ze.zesDeviceGet, drv):
            for sensor in handles(ze.zesDeviceEnumTemperatureSensors, dev):
                c = ctypes.c_double(0)
                if ze.zesTemperatureGetState(sensor, ctypes.byref(c)) == 0:
                    temps.append(c.value)
    return max(temps) if temps else None


def cool():
    """Hold a new job back while the card is hot. A job already running is never interrupted."""
    t = gpu_c()
    if t is None or t < HOT_C:
        return
    print(f"GPU at {t:.0f} C, waiting for {COOL_C} C before starting", file=sys.stderr)
    while (gpu_c() or 0) >= COOL_C:
        time.sleep(20)


def server_pids():
    return [pid for pid, _ in tasks() or []]


def freeze(pids, on):
    """Suspend or resume those processes; returns how many Windows actually suspended or resumed."""
    nt, done = ctypes.windll.ntdll, 0
    for pid in pids:
        h = ctypes.windll.kernel32.OpenProcess(0x0800, False, pid)      # PROCESS_SUSPEND_RESUME
        if h:
            done += (nt.NtSuspendProcess if on else nt.NtResumeProcess)(ctypes.c_void_p(h)) == 0
            ctypes.windll.kernel32.CloseHandle(ctypes.c_void_p(h))
    return done


class HeatWatch:
    """While a job runs: freeze the model server at PAUSE_C, let it go on at COOL_C. `with HeatWatch(): ...`"""
    def __enter__(self):
        self.done, self.paused, self.unguarded = threading.Event(), 0, False
        self.thread = threading.Thread(target=self.run, daemon=True)
        self.thread.start()
        return self

    def run(self):
        while not self.done.wait(15):
            t = gpu_c()
            if t is None or t < PAUSE_C:
                continue
            pids = server_pids()
            if not freeze(pids, True):
                # seen from a sandbox that may not list or open the server process: say so instead of claiming a pause
                print(f"GPU at {t:.0f} C mid-job and the model server could NOT be paused (process not listed or not openable)", file=sys.stderr)
                self.unguarded = True
                self.done.wait(60)
                continue
            print(f"GPU at {t:.0f} C mid-job: model server paused until {COOL_C} C", file=sys.stderr)
            t0 = time.time()
            while not self.done.is_set() and (gpu_c() or 0) >= COOL_C:
                time.sleep(15)
            freeze(pids, False)
            self.paused += time.time() - t0

    def __exit__(self, *exc):
        self.done.set()
        self.thread.join()


def listening(port):
    with socket.socket() as s:
        s.settimeout(0.5)
        return s.connect_ex(("127.0.0.1", port)) == 0


def get(path):
    try:
        with urllib.request.urlopen(URL + path, timeout=3) as r:
            return json.load(r)
    except (urllib.error.URLError, OSError, ValueError):
        return None


def up():
    return get("/health") is not None


def loaded():
    """What the running server says it has loaded: 'file.gguf, N tokens of context, vision'. llama.cpp and inferzero differ in shape."""
    p = get("/props") or {}
    ctx = (p.get("default_generation_settings") or {}).get("n_ctx") or p.get("n_ctx", "?")
    name = os.path.basename(p.get("model_path") or p.get("model") or "?") + (f" on {p['engine']}" if p.get("engine") else "")
    return f"{name}, {ctx} tokens of context{', vision' if (p.get('modalities') or {}).get('vision') else ''}"


def tasks():
    """[(pid, working set in GB)] for the model server processes; None when Windows would not list processes at all."""
    r = subprocess.run(["tasklist", "/FO", "CSV", "/NH"], capture_output=True, text=True)
    if r.returncode != 0 or '","' not in r.stdout:
        return None
    rows = [line.strip().strip('"').split('","') for line in r.stdout.splitlines() if line.lower().startswith(tuple('"' + n for n in SERVERS))]
    return [(int(r[1]), int(r[-1].strip(" K").replace(",", "")) / 2**20) for r in rows]


def server_ram():
    """'5.4 GB of RAM', or a plain statement that it could not be read: an empty list while the server answers is not zero."""
    t = tasks()
    return f"{sum(gb for _, gb in t):.1f} GB of RAM" if t else "RAM not readable (its process is not listed, so the heat pause cannot reach it either)"


def status():
    print(f"model server: {'up: ' + loaded() + ', ' + server_ram() if up() else 'down'} ({URL})")
    print(f"ComfyUI: {'up (shares the GPU: stop one before using the other)' if listening(8188) else 'down'}")
    t = gpu_c()
    print(f"GPU: {'no reading' if t is None else format(t, '.0f') + ' C'} (new jobs wait above {HOT_C} C)")
    print(f"free RAM: {free_gb():.1f} GB (start needs {MIN_FREE_GB['q4']} for q4, {MIN_FREE_GB['q3']} for q3)")


def wait_up(build):
    for _ in range(120):
        time.sleep(3)
        if up():
            print(f"model server up: {loaded()}, {server_ram()}", file=sys.stderr)
            return
    sys.exit("The model server did not answer within 6 minutes. See the server-agent log in the logs folder.")


def start(force=False, build="q4"):
    if up():
        return
    need = MIN_FREE_GB[build]
    if not force:
        if listening(8188):
            sys.exit("ComfyUI is running and needs the GPU. Stop it first, or pass --force.")
        if free_gb() < need:
            sys.exit(f"Only {free_gb():.1f} GB of RAM is free; the {build} build needs about {need}. Close something, or pass --force.")
    # The launcher kills any llama-server before starting its own, so two callers must not both run it.
    if os.path.exists(LOCK) and time.time() - os.path.getmtime(LOCK) > 600:
        os.unlink(LOCK)
    try:
        os.close(os.open(LOCK, os.O_CREAT | os.O_EXCL))
    except FileExistsError:
        return wait_up(build)                       # another caller is starting it
    try:
        bat = next(p for p in (os.path.join(ROOT, BUILDS[build]), os.path.join(ROOT, "launchers", BUILDS[build])) if os.path.isfile(p))
        # no inherited pipes: a caller that captures this script's output would otherwise wait until the server exits
        subprocess.Popen(["cmd", "/c", "start", "Qwen agent server", "/min", bat], cwd=ROOT,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        wait_up(build)
    finally:
        os.unlink(LOCK)


def stop():
    # Every llama-server, as stop-qwen.bat does: only one may ever run on this PC.
    subprocess.run(["taskkill", "/F", "/IM", "llama-server.exe"], capture_output=True)
    print("model server stopped")


def prompt_text(arg):
    text = arg if arg not in (None, "-") else sys.stdin.read()
    if not text.strip():
        sys.exit("No prompt: pass it as the argument or on stdin.")
    return text


def fail(msg):
    print(msg, file=sys.stderr)
    sys.exit(2)


def image_part(path):
    """The server reads PNG and JPEG. It drops anything else (WebP) without an error and the model then makes the picture up."""
    if os.path.splitext(path)[1].lower() in (".png", ".jpg", ".jpeg"):
        with open(path, "rb") as f:
            data, kind = f.read(), mimetypes.guess_type(path)[0]
    elif Image:
        buf = io.BytesIO()
        Image.open(path).convert("RGB").save(buf, "PNG")
        data, kind = buf.getvalue(), "image/png"
    else:
        sys.exit(f"{path}: the model server only reads PNG and JPEG, and Pillow is not installed to convert it.")
    return {"type": "image_url", "image_url": {"url": f"data:{kind};base64,{base64.b64encode(data).decode()}"}}


def ask(a):
    text = prompt_text(a.prompt)
    for path in a.file:
        with open(path, encoding="utf-8") as f:
            text += f"\n\n===== {path} =====\n{f.read()}"
    content = [{"type": "text", "text": text}]
    content += [image_part(path) for path in a.image]
    body = {"model": MODEL, "messages": [{"role": "user", "content": content if a.image else text}], "max_tokens": a.max_tokens}
    if a.system:
        body["messages"].insert(0, {"role": "system", "content": a.system})
    if a.no_think:
        body["chat_template_kwargs"] = {"enable_thinking": False}
    if a.temp is not None:
        body["temperature"] = a.temp
    if a.json:
        body["response_format"] = {"type": "json_object"}
    start(a.force, a.build)
    cool()
    t0 = time.time()
    req = urllib.request.Request(URL + "/v1/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"})
    try:
        with HeatWatch() as heat, urllib.request.urlopen(req, timeout=7200) as r:
            out = json.load(r)
    except urllib.error.HTTPError as e:
        fail(f"model server refused the request ({e.code}): {e.read().decode(errors='replace')[:600]}")
    choice, t, u = out["choices"][0], out.get("timings", {}), out.get("usage", {})
    answer = (choice["message"].get("content") or "").strip()
    print(f"{loaded()}: {u.get('prompt_tokens', '?')} tokens in at {t.get('prompt_per_second', 0):.0f}/s, "
          f"{u.get('completion_tokens', '?')} out at {t.get('predicted_per_second', 0):.0f}/s, {time.time() - t0:.0f} s, "
          f"finish: {choice.get('finish_reason')}, GPU {gpu_c() or 0:.0f} C"
          + (f", paused {heat.paused:.0f} s to cool" if heat.paused else "") + (", RAN HOT WITHOUT A PAUSE" if heat.unguarded else ""), file=sys.stderr)
    if a.image and u.get("prompt_tokens", 0) < 200 * len(a.image):
        fail("The server took in too few tokens for the images attached, so it did not see them. Nothing written.")
    if choice.get("finish_reason") == "length":
        fail("The answer was cut off at --max-tokens (reasoning counts toward it). Raise it, or use --no-think. Nothing written.")
    if not answer:
        fail("The model returned no answer text. Nothing written.")
    if a.json:
        if answer.startswith("```"):                 # Qwen fences its JSON even when asked for a bare object
            answer = answer.strip("`").removeprefix("json").strip()
        try:
            json.loads(answer)
        except ValueError:
            fail("The answer is not valid JSON. Nothing written. It began: " + answer[:300])
    emit(answer, a.out)


def agent_home():
    """Give Hermes a home of this script's own instead of the owner's. Its config points at the server in use, it holds
    no API keys for a fallback to reach an outside service with, and session titles are off: on a one-slot server that
    side request collides with each model call and times out three times, 30 s apiece."""
    p = get("/props") or {}
    ctx = (p.get("default_generation_settings") or {}).get("n_ctx") or p.get("n_ctx") or 65536
    os.makedirs(AGENT_HOME, exist_ok=True)
    with open(os.path.join(AGENT_HOME, "config.yaml"), "w", encoding="utf-8") as f:
        f.write(f"model:\n  default: {MODEL}\n  provider: custom\n  base_url: {URL}/v1\n  context_length: {ctx}\n"
                "auxiliary:\n  title_generation:\n    enabled: false\nterminal:\n  backend: local\n  cwd: .\n  timeout: 180\n")
    return AGENT_HOME


def agent(a):
    if not os.path.isfile(HERMES):
        sys.exit("Hermes is not installed at " + HERMES)
    work = os.path.abspath(a.dir)
    task = prompt_text(a.prompt)
    rules = os.path.join(work, "AGENTS.md")
    if os.path.isfile(rules):                       # --ignore-rules below also skips the project's own rules, so hand them over here
        with open(rules, encoding="utf-8") as f:
            task = f"Project rules (AGENTS.md), which you must follow:\n{f.read()}\n\n===== Task =====\n{task}"
    start(a.force, a.build)
    cool()
    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8") as f:
        f.write(task)
    # --ignore-rules keeps Hermes's default persona and any AGENTS.md it finds on its own out of the prompt
    cmd = [HERMES, "chat", "-Q", "--query-file", f.name, "--in", work, "--ignore-rules", "--provider", "custom", "-m", MODEL,
           "-t", a.toolsets, "--max-turns", str(a.max_turns)] + (["--yolo"] if a.yolo else [])
    t0 = time.time()
    try:
        with HeatWatch():
            run = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace",
                                 env=dict(os.environ, HERMES_HOME=agent_home()))
    finally:
        os.unlink(f.name)
    print(f"{loaded()}: Hermes finished in {time.time() - t0:.0f} s, exit {run.returncode}, GPU {gpu_c() or 0:.0f} C", file=sys.stderr)
    if run.returncode:
        fail(f"Hermes failed:\n{run.stderr[-2000:] or run.stdout[-2000:]}")
    if not run.stdout.strip():
        fail("Hermes printed no final message. Nothing written.")
    emit(re.sub(r"\x1b\[[0-9;]*m", "", run.stdout).strip(), a.out)    # Hermes colours the diffs it shows before its final message


def emit(text, path):
    if path:
        with open(path, "w", encoding="utf-8") as f:
            f.write(text + "\n")
    else:
        sys.stdout.reconfigure(encoding="utf-8")
        print(text)


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("status")
    s = sub.add_parser("start")
    s.add_argument("--force", action="store_true")
    s.add_argument("--build", choices=BUILDS, default="q4")
    sub.add_parser("stop")
    for name in ("ask", "agent"):
        s = sub.add_parser(name)
        s.add_argument("prompt", nargs="?")
        s.add_argument("-o", "--out", help="write the answer to this file instead of stdout")
        s.add_argument("--force", action="store_true", help="start the server even if ComfyUI is up or RAM is short")
        s.add_argument("--build", choices=BUILDS, default="q4", help="which build to start if the server is down")
        if name == "ask":
            s.add_argument("-f", "--file", action="append", default=[], help="text file appended to the prompt (repeatable)")
            s.add_argument("-i", "--image", action="append", default=[], help="image the model should look at (repeatable)")
            s.add_argument("-s", "--system", help="system prompt")
            s.add_argument("--no-think", action="store_true", help="skip the reasoning pass: faster, a little weaker")
            s.add_argument("--max-tokens", type=int, default=8192, help="cap on reasoning plus answer")
            s.add_argument("--temp", type=float)
            s.add_argument("--json", action="store_true", help="ask for a JSON object back")
        else:
            s.add_argument("--in", dest="dir", required=True, help="folder the agent works in")
            s.add_argument("-t", "--toolsets", default="file,terminal", help="Hermes toolsets, e.g. file,terminal,web,vision")
            s.add_argument("--max-turns", type=int, default=40)
            s.add_argument("--yolo", action="store_true", help="let it run commands Hermes would ask approval for")
    a = p.parse_args()
    {"status": status, "start": lambda: start(a.force, a.build), "stop": stop, "ask": lambda: ask(a), "agent": lambda: agent(a)}[a.cmd]()
