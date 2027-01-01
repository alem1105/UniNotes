#!/usr/bin/env python3
"""Compila in modo incrementale i sorgenti Typst selezionati.

Esempi:
  python3 scripts/typst_compile.py --check --base <base> --head <head>
  python3 scripts/typst_compile.py --write --base <base> --head <head>
  python3 scripts/typst_compile.py --write --targets "appunti/Triennale/Terzo Anno/Automi"
  python3 scripts/typst_compile.py --write --all

Modalità:
- `--check` (default): compila in `_build/typst/` senza toccare il repository
- `--write`: aggiorna i PDF accanto ai rispettivi `.typ` e rimuove i PDF orfani

Senza `--base/--head`, `--targets` e `--all` compila solo gli entrypoint privi di PDF.
Con `--base/--head` compila solo gli entrypoint toccati dalle modifiche; se l'intervallo
Git non è disponibile non ricompila nulla (invece di forzare tutti i PDF).
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
from pathlib import Path

from typst_changes import BuildPlan, TargetError, default_root, make_plan


def append_summary(lines: list[str]) -> None:
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if not summary_path:
        return
    try:
        with open(summary_path, "a", encoding="utf-8") as handle:
            handle.write("\n".join(lines) + "\n")
    except OSError:
        pass


def write_summary(
    mode: str,
    plan: BuildPlan,
    compiled: list[tuple[str, str]],
    removed: list[str],
    failures: list[tuple[str, str]],
) -> None:
    lines = ["### Compilazione Typst", ""]
    lines.append(f"- Modalità: {'scrittura nel repository' if mode == 'write' else 'verifica'}")
    lines.append(f"- File compilati: {len(compiled)}")
    lines.append(f"- PDF rimossi: {len(removed)}")
    lines.append(f"- Errori: {len(failures)}")
    lines.append("")
    if plan.warnings:
        lines.append("**Avvisi**")
        for warning in plan.warnings:
            lines.append(f"- {warning}")
        lines.append("")
    if compiled:
        lines.append("**Compilati**")
        for rel, reason in compiled:
            lines.append(f"- `{rel}` — {reason}")
        lines.append("")
    if removed:
        lines.append("**PDF rimossi**")
        for rel in removed:
            lines.append(f"- `{rel}`")
        lines.append("")
    if failures:
        lines.append("**Errori**")
        for rel, message in failures:
            first = message.strip().splitlines()[0] if message.strip() else "errore"
            lines.append(f"- `{rel}` — {first[:400]}")
        lines.append("")
    if not compiled and not removed and not failures:
        lines.append("Nessun file Typst da compilare.")
        lines.append("")
    append_summary(lines)
    if hasattr(sys.stdout, "reconfigure"):
        try:
            sys.stdout.reconfigure(encoding="utf-8")
        except Exception:
            pass
    print("\n".join(lines))


def run_typst(
    typst_bin: str,
    root: Path,
    rel_src: str,
    out_pdf: Path,
    timeout: int = 240,
) -> tuple[bool, str]:
    out_pdf.parent.mkdir(parents=True, exist_ok=True)
    cmd = [typst_bin, "compile", "--root", "."]
    fonts_dir = root / "fonts"
    if fonts_dir.is_dir():
        cmd += ["--font-path", "fonts"]
    cmd += [rel_src, str(out_pdf)]
    env = os.environ.copy()
    env["NO_COLOR"] = "1"
    env.setdefault("CLICOLOR", "0")
    try:
        proc = subprocess.run(
            cmd,
            cwd=root,
            capture_output=True,
            text=True,
            timeout=timeout,
            env=env,
        )
    except FileNotFoundError:
        return False, f"Eseguibile Typst non trovato: {typst_bin}"
    except subprocess.TimeoutExpired:
        return False, f"Timeout di {timeout}s durante la compilazione"
    if proc.returncode == 0 and out_pdf.is_file():
        return True, ""
    message = (proc.stderr or proc.stdout or "").strip()
    if not message:
        message = f"Compilazione fallita (codice {proc.returncode})"
    return False, message


def annotate_error(rel: str, message: str) -> None:
    if not os.environ.get("GITHUB_ACTIONS"):
        return
    first = message.strip().splitlines()[0] if message.strip() else "errore"
    first = first.replace("%", "%25").replace("\r", "").replace("\n", "%0A")
    print(f"::error file={rel}::{first[:500]}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    mode_group = parser.add_mutually_exclusive_group()
    mode_group.add_argument("--check", action="store_true", help="compila in _build/typst (default)")
    mode_group.add_argument("--write", action="store_true", help="aggiorna i PDF nel repository")
    parser.add_argument("--root", type=Path, default=default_root(), help="radice del repository")
    parser.add_argument("--base", help="commit/ref di partenza (escluso)")
    parser.add_argument("--head", help="commit/ref di arrivo (incluso)")
    parser.add_argument("--all", action="store_true", help="ricompila tutti gli entrypoint")
    parser.add_argument(
        "--targets",
        action="append",
        help=(
            "file .typ/.pdf, cartella corso o elenco separato da virgole da compilare "
            "(ripetibile; es. --targets \"appunti/Triennale/Terzo Anno/Automi\")"
        ),
    )
    parser.add_argument(
        "--out-dir",
        default="_build/typst",
        help="cartella di output in modalità --check (default: _build/typst)",
    )
    parser.add_argument(
        "--typst",
        default=os.environ.get("TYPST", "typst"),
        help="eseguibile Typst da usare (default: $TYPST o 'typst')",
    )
    parser.add_argument("--timeout", type=int, default=240, help="timeout per singolo file in secondi")
    args = parser.parse_args()

    root = args.root.resolve()
    mode = "write" if args.write else "check"
    try:
        plan = make_plan(
            root,
            base=args.base,
            head=args.head,
            force_all=args.all,
            targets=args.targets,
        )
    except TargetError as exc:
        print(f"Errore nella selezione dei file: {exc}", file=sys.stderr)
        return 2

    out_dir = Path(args.out_dir)
    if not out_dir.is_absolute():
        out_dir = (root / out_dir).resolve()
    else:
        out_dir = out_dir.resolve()

    if mode == "check":
        if out_dir == root or out_dir in root.parents:
            parser.error("--out-dir non può essere la radice del repository o un suo antenato")
        if out_dir.exists():
            shutil.rmtree(out_dir)
        out_dir.mkdir(parents=True, exist_ok=True)

    compiled: list[tuple[str, str]] = []
    removed: list[str] = []
    failures: list[tuple[str, str]] = []

    typst_bin = args.typst
    typst_missing = bool(plan.compile) and shutil.which(typst_bin) is None
    if typst_missing:
        warning = f"Eseguibile Typst non trovato: {typst_bin} (installa Typst o usa --typst)"
        print(f"Errore: {warning}", file=sys.stderr)

    for rel in plan.compile:
        reason = plan.reasons.get(rel, "modificato")
        if mode == "write":
            out_pdf = root / f"{rel[:-4]}.pdf"
        else:
            out_pdf = out_dir / Path(rel).with_suffix(".pdf")
        if typst_missing:
            failures.append((rel, warning))
            annotate_error(rel, warning)
            continue
        ok, message = run_typst(typst_bin, root, rel, out_pdf, timeout=args.timeout)
        if ok:
            compiled.append((rel, reason))
            display = out_pdf.relative_to(root).as_posix() if out_pdf.is_relative_to(root) else str(out_pdf)
            print(f"Compilato: {rel} -> {display} ({reason})")
        else:
            failures.append((rel, message))
            annotate_error(rel, message)
            print(f"Errore: {rel}\n{message}", file=sys.stderr)

    if not failures and mode == "write":
        for rel_pdf in plan.remove_pdfs:
            pdf_path = root / rel_pdf
            typ_path = root / f"{rel_pdf[:-4]}.typ"
            if typ_path.exists() or not pdf_path.exists():
                continue
            pdf_path.unlink()
            removed.append(rel_pdf)
            print(f"Rimosso: {rel_pdf} (sorgente eliminato)")

    write_summary(mode, plan, compiled, removed, failures)
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
