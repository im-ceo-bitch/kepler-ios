#!/usr/bin/env python3
"""Read-only checks on client build inputs. Does not need a backend checkout."""
from pathlib import Path
import hashlib
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
ORIGIN = "https://iumrah-backend.helloiumrah.workers.dev"
CLIENT = ("Sources", "WidgetExtension", "Packages", "Resources")
BUILD = ("project.yml", "scripts/ci_preflight.py", "scripts/test_client_boundary.sh",
         "scripts/test_api_transport.sh", "Sources/Core/AppConfig.swift")
SERVER_FILES = {".js", ".mjs", ".cjs", ".ts", ".tsx", ".rs", ".wasm", ".sql", ".py", ".go",
                ".pem", ".key", ".p8", ".p12", ".sh", ".rb"}
SERVER_NAMES = {"backend", "cleanup", "node_modules", "cargo.toml", "package.json",
                "functions", "wrangler.toml", "wrangler.json", "wrangler.jsonc", ".dev.vars"}
# Do not print source lines, URLs or values of possible secrets in CI logs.
PATTERNS = {
    "server credential": re.compile(
        r"-----BEGIN [A-Z ]*PRIVATE KEY-----|\b(?:sk-(?:proj-)?[\w-]{24,}|AKIA[A-Z0-9]{16})\b"
        r"|\b\d{7,12}:[\w-]{32,}\b|[?&](?:api_?key|access_key|client_secret)=[\w-]{10,}"
        r"|\b\w*(?:api_?key|private_?key|client_?secret|bot_?token|secret_?key|webhook_?secret|"
        r"service_role_key|nuitee_token|travelpayouts_token|cloudflare_api_token)\b[\x22']?"
        r"(?:\s*:\s*String)?\s*[:=]\s*[\x22'](?!\\\()[^\x22'\n]{6,}"
        r"|<key>[^<]*(?:api_?key|private_?key|client_?secret|bot_?token)</key>\s*<string>[^<]+", re.I),
    "server runtime": re.compile(
        r"(?m)^\s*(?:@_exported\s+)?import\s+(?:Vapor|Fluent|Hummingbird|SwiftAWSLambdaRuntime)\b"
        r"|\b(?:D1Database|R2Bucket|DurableObjectNamespace)\b|addEventListener\(['\x22]fetch['\x22]"),
    "private provider endpoint": re.compile(
        r"https?://(?:api\.telegram\.org/bot|api\.apple\.push\.com/|api\.push\.apple\.com/"
        r"|fcm\.googleapis\.com/|api\.cloudflare\.com/|api\.openai\.com/)", re.I),
}
DEPENDENCY = re.compile(r"(?<![\w.-])(?:backend|cleanup)(?:[/\\]|(?=[\x22'\],)]|$))|\bwrangler\s+(?:deploy|dev|publish)\b", re.I)
errors = []


def report(path, label):
    errors.append(f"{path.relative_to(ROOT)} • {label}")


def inspect_build(path):
    text = path.read_text(encoding="utf-8")
    for number, line in enumerate(text.splitlines(), 1):
        if not line.lstrip().startswith(("#", "//")) and DEPENDENCY.search(line):
            report(path, f"server path or command in build input at line {number}")
    if path.name == "project.yml":
        references = re.findall(r"(?m)^\s*(?:-\s*)?path:\s*([^#\n]+)", text)
        if not references:
            report(path, "missing XcodeGen inputs")
        for reference in references:
            entry = Path(reference.strip().strip("'\x22"))
            if (entry.is_absolute() or ".." in entry.parts or entry.parts[:1] not in
                    [(name,) for name in CLIENT] or not (ROOT / entry).exists()):
                report(path, f"unexpected or missing project path {entry}")


def main():
    for name in BUILD:
        if not (ROOT / name).is_file():
            report(ROOT / name, "required client input missing")
    for name in ("Backend", "wrangler.toml", "wrangler.json", "wrangler.jsonc", ".dev.vars"):
        if (ROOT / name).exists():
            report(ROOT / name, "unexpected server input at project root")
    scanned = 0
    for name in CLIENT:
        base = ROOT / name
        if base.is_symlink() or not base.is_dir():
            report(base, "missing or linked client root")
            continue
        for path in base.rglob("*"):
            if (path.is_symlink() or path.name.lower() in SERVER_NAMES or
                    path.name.startswith(".env") or path.suffix.lower() in SERVER_FILES):
                report(path, "server file, key or linked input")
                continue
            if not path.is_file() or path.suffix.lower() in {".png", ".jpg", ".jpeg", ".wav", ".mp4"}:
                continue
            scanned += 1
            if path.relative_to(ROOT).as_posix() == "Packages/IumrahVoiceCore/Sources/IumrahVoiceCore/Resources/Cloud.bin":
                # The signed-off 8,500 × 12 Float32 particle table is not UTF-8.
                # Pin its full content instead of permitting arbitrary binaries.
                data = path.read_bytes()
                if hashlib.sha256(data).hexdigest() != "d65c63ab8e195d4868484bdf98cd581ed436ecffde342d93ff9866266b3a78cc":
                    report(path, "unexpected voice particle resource")
                continue
            text = path.read_text(encoding="utf-8")
            for label, rule in PATTERNS.items():
                match = rule.search(text)
                if match:
                    report(path, f"{label} at line {text.count(chr(10), 0, match.start()) + 1}")
            if path.name == "AppConfig.swift":
                matches = re.findall(r'(?m)^\s*static let apiBaseURL\s*=\s*URL\(string:\s*"([^"]+)"\)', text)
                if matches != [ORIGIN]:
                    report(path, "production API origin changed")
            elif "workers.dev" in text.lower().replace("applinks:" + ORIGIN[8:], ""):
                report(path, "Worker origin outside AppConfig")
            if path.name == "Package.swift":
                inspect_build(path)
    workflows = ROOT / ".github/workflows"
    scripts = [p for p in (ROOT / "scripts").glob("*") if p.suffix in {".py", ".sh", ".rb"}
               and p.name != Path(__file__).name]
    for path in [ROOT / "project.yml", *scripts, *workflows.glob("testflight*.y*ml")]:
        inspect_build(path)
    if errors:
        print("\n".join(sorted(errors)), file=sys.stderr)
        return 1
    print(f"PASS • checked {scanned} client inputs and isolated build paths")
    return 0


if __name__ == "__main__":
    sys.exit(main())
