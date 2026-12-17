#!/usr/bin/env python3
"""Añade a CHANGELOG.md el detalle de cada PR, debajo de su línea.

git-cliff escribe una línea por PR con su título y su enlace, «… ([#35](…/pull/35))».
Este script lee la descripción de ese PR en GitHub y pone debajo, con sangría, sus
puntos: las listas y tablas de las secciones de cambios. Se salta las secciones de
pruebas, pendientes y notas para revisar. Si la descripción no tiene listas, usa su
primer párrafo.

    python3 .github/scripts/changelog_detalle.py CHANGELOG.md            # todas las versiones
    python3 .github/scripts/changelog_detalle.py --latest CHANGELOG.md notas.md

Con --latest solo toca la primera versión del archivo (la que se está publicando).
Las líneas que ya tienen detalle debajo no se tocan, así que se puede correr varias veces.
Usa `gh api`, con el token de GH_TOKEN o el de `gh auth login`.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys

PLAIN = re.compile(r"^- (?:\*\*\[INCOMPATIBLE\]\*\* )?(?:\*\*[^*]+:\*\* )?(.+?)\s*$")
ENTRY = re.compile(r"^- .*\(\[#(\d+)\]\((https://github\.com/([^/\s]+/[^/\s]+)/pull/\d+)\)\)\s*$")
VERSION = re.compile(r"^## \[")
# Secciones que no son cambios del producto.
SKIP = re.compile(
    r"prueba|test|verific|c[oó]mo probar|how to (test|verify)|pendiente|despu[eé]s del merge|"
    r"fuera del repo|outside the repo|para revisar|revisi[oó]n|review|captura|screenshot|checklist|"
    r"lo que no cambia|no cambia|not change|unchanged|fuera de alcance|out of scope|notas? para|"
    r"riesgo|risk|rollback|deploy|despliegue|c[oó]mo se hizo|how it was",
    re.I,
)
# Títulos genéricos: su contenido va sin grupo.
GENERIC = re.compile(
    r"^(cambios|changes|qu[eé] cambia|what changes|what changed|resumen|summary|detalle|details|"
    r"descripci[oó]n|description|novedades|qu[eé] hace|what it does|motivo|por qu[eé]|why)\b",
    re.I,
)
BULLET = re.compile(r"^(\s*)(?:[-*+]|\d+[.)])\s+(.*)$")
MAX_LINES = 40


def pr_body(repo: str, number: str, cache: dict) -> str:
    key = f"{repo}#{number}"
    if key not in cache:
        r = subprocess.run(["gh", "api", f"repos/{repo}/pulls/{number}"], capture_output=True, text=True)
        cache[key] = (json.loads(r.stdout).get("body") or "") if r.returncode == 0 else ""
        if r.returncode != 0:
            print(f"aviso: no se pudo leer {key}: {r.stderr.strip()[:200]}", file=sys.stderr)
    return cache[key]


def commit_bodies() -> dict:
    """Cuerpo de cada commit del repo, por su asunto sin prefijo (en minúsculas)."""
    r = subprocess.run(["git", "log", "--all", "--format=%s%x1f%b%x1e"], capture_output=True, text=True)
    out: dict = {}
    for rec in r.stdout.split("\x1e"):
        if "\x1f" not in rec:
            continue
        subject, body = rec.strip("\n").split("\x1f", 1)
        key = re.sub(r"^[a-z]+(\([^)]*\))?!?:\s*", "", subject.strip()).lower()
        if body.strip() and key not in out:
            out[key] = body
    return out


def clean(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def details(body: str) -> list[str]:
    """Las líneas del detalle, ya con su sangría relativa («- …», «  - …»)."""
    body = re.sub(r"<!--.*?-->", "", body or "", flags=re.S).replace("\r", "")
    items: list[tuple[str | None, int, str]] = []
    paragraphs: list[str] = []
    para: list[str] = []
    skipping = False
    group: str | None = None
    in_code = False
    table_head = False
    base_indent: int | None = None

    def end_para():
        nonlocal para
        if para and not skipping:
            paragraphs.append(clean(" ".join(para)))
        para = []

    for raw in body.split("\n"):
        s = raw.strip()
        if s.startswith("```"):
            in_code = not in_code
            continue
        if in_code:
            continue
        if not s:
            end_para()
            table_head = False
            continue
        if re.match(r"^(🤖|Generated with|Co-Authored-By|Signed-off-by|BREAKING CHANGE)", s, re.I):
            continue
        heading = re.match(r"^#{1,6}\s+(.*?)\s*#*$", s)
        bold = re.match(r"^\*\*([^*]+?)\*\*:?$", s)
        if heading or bold:
            end_para()
            title = clean((heading or bold).group(1)).rstrip(":")
            if SKIP.search(title):
                skipping = True
            elif GENERIC.search(title):
                skipping, group = False, None
            elif heading:
                skipping, group = False, title
            elif not skipping:
                group = title
            base_indent = None
            continue
        if skipping:
            continue
        if s.startswith("|"):
            end_para()
            cells = [clean(c) for c in s.strip("|").split("|")]
            if all(re.fullmatch(r":?-{2,}:?", c) for c in cells if c):
                continue
            if not table_head:
                table_head = True  # la primera fila son los títulos
                continue
            cells = [c for c in cells if c]
            if cells:
                items.append((group, 0, ": ".join(cells[:2]) if len(cells) > 1 else cells[0]))
            continue
        m = BULLET.match(raw)
        if m:
            end_para()
            text = clean(m.group(2))
            if re.match(r"^\[[ xX]\]", text):  # casillas de una lista de tareas
                continue
            indent = len(m.group(1).replace("\t", "    "))
            if base_indent is None or indent < base_indent:
                base_indent = indent
            level = min(2, (indent - base_indent + 1) // 2)
            items.append((group, level, text))
            continue
        if raw[:1] in (" ", "\t") and items:  # continuación del punto anterior
            g, lvl, t = items[-1]
            items[-1] = (g, lvl, clean(t + " " + s))
            continue
        para.append(s)
    end_para()

    if not items:
        first = next((p for p in paragraphs if not p.startswith("**") or len(p) > 80), "")
        if not first:
            return []
        return [f"- {first if len(first) <= 400 else first[:397].rsplit(' ', 1)[0] + '…'}"]

    out: list[str] = []
    seen: set[str | None] = set()
    for g, lvl, t in items:
        shift = 0
        if g is not None:
            shift = 1
            if g not in seen:
                seen.add(g)
                out.append(f"- **{g}:**")
        out.append("  " * (lvl + shift) + f"- {t}")
    if len(out) > MAX_LINES:
        out = out[: MAX_LINES - 1] + ["- … (el resto, en el PR)"]
    return out


def process(path: str, latest: bool, cache: dict) -> int:
    with open(path, encoding="utf-8") as fh:
        lines = fh.read().split("\n")
    out: list[str] = []
    versions = 0
    added = 0
    for i, line in enumerate(lines):
        out.append(line)
        if VERSION.match(line):
            versions += 1
        if latest and versions > 1:
            continue
        if not line.startswith("- "):
            continue
        nxt = lines[i + 1] if i + 1 < len(lines) else ""
        if nxt.startswith("  - "):
            continue  # ya tiene detalle
        m = ENTRY.match(line)
        if m:
            number, _, repo = m.groups()
            detail = details(pr_body(repo, number, cache))
        else:  # commit directo a la rama principal: su cuerpo
            if "commits" not in cache:
                cache["commits"] = commit_bodies()
            p = PLAIN.match(line)
            body = cache["commits"].get(p.group(1).lower(), "") if p else ""
            detail = details(body) if body else []
        out.extend("  " + d for d in detail)
        added += bool(detail)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write("\n".join(out))
    return added


def main(argv: list[str]) -> int:
    latest = "--latest" in argv
    files = [a for a in argv if a != "--latest"]
    if not files:
        print(__doc__, file=sys.stderr)
        return 2
    cache: dict = {}
    for f in files:
        n = process(f, latest, cache)
        print(f"{f}: detalle añadido a {n} entradas")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
