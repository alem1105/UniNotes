#!/usr/bin/env python3
"""Seleziona i sorgenti Typst da compilare in base alle modifiche Git o a richieste esplicite.

Convenzioni (cartella `appunti/`):
- gerarchia consigliata: `appunti/Triennale/<Anno>/<Corso>/...` e
  `appunti/Magistrale/<Corso>/...` (vedi `notes_layout.py`); i percorsi fuori schema
  restano supportati come `Altri appunti`
- un `.typ` è un **entrypoint** se non è condiviso e non viene incluso/importato
  da nessun altro `.typ` (es. `appunti/Triennale/Terzo Anno/Sicurezza/main.typ`,
  mentre i capitoli `#include`ati da `main.typ` sono dipendenze)
- sono condivisi i file `.typ` con nome che inizia con `_`, quelli in cartelle
  che iniziano con `_` e quelli direttamente dentro `appunti/`

Regole di selezione:
- entrypoint modificato/aggiunto -> compila solo quello
- capitolo/dipendenza `.typ` modificata -> compila gli entrypoint che la usano
- file condiviso modificato/eliminato -> compila gli entrypoint che lo usano
  (se nessuno lo importa, avvisa e non compila nulla automaticamente)
- altro asset modificato/eliminato in `appunti/<Corso>/` (o in una cartella
  superiore della gerarchia, es. l'anno) -> ricompila gli entrypoint interessati
- modifiche alle note `.md` (o a soli `.pdf`/HTML/CSS/JS) -> nessuna compilazione
- entrypoint `.typ` eliminato -> rimuovi il PDF fratello (solo in scrittura)
- intervallo Git non disponibile (primo push, nuovo branch, history incompleta):
  nessuna compilazione automatica; non si ricompila tutto il repository
- richieste esplicite (`targets`): compila gli entrypoint indicati da file o cartelle
- senza `--base/--head` né richieste esplicite (uso locale) compila gli entrypoint
  a cui manca il PDF
"""

from __future__ import annotations

import argparse
import json
import posixpath
import re
import subprocess
from dataclasses import dataclass, field
from pathlib import Path, PurePosixPath

from notes_layout import NOTES_DIR, categorize_file

IMPORT_RE = re.compile(r'^\s*#(?:include|import)\s+"([^"]+\.typ)"', re.MULTILINE)
SKIPPED_SUFFIXES = (".md", ".markdown", ".canvas")


class TargetError(ValueError):
    """Una richiesta esplicita non corrisponde a nessun entrypoint Typst."""


@dataclass
class BuildPlan:
    compile: list[str] = field(default_factory=list)
    remove_pdfs: list[str] = field(default_factory=list)
    reasons: dict[str, str] = field(default_factory=dict)
    warnings: list[str] = field(default_factory=list)
    full: bool = False


def default_root() -> Path:
    return Path(__file__).resolve().parent.parent


def _parts(rel: str) -> tuple[str, ...]:
    return PurePosixPath(rel).parts


def is_shared(rel: str) -> bool:
    """True per i .typ condivisi dentro appunti/."""
    parts = _parts(rel)
    if not rel.endswith(".typ") or not parts or parts[0] != NOTES_DIR:
        return False
    rest = parts[1:]
    if not rest or len(rest) == 1:
        return True
    return any(part.startswith("_") for part in rest)


def course_prefix(rel: str) -> str | None:
    """Cartella del corso (o antenato di corso) per un file sotto appunti/."""
    category = categorize_file(rel)
    return category.prefix if category else None


def entrypoints_for_asset(rel: str, entrypoints: list[str]) -> list[str] | None:
    """Entrypoint influenzati da un asset; None se l'asset è condiviso/globale."""
    prefix = course_prefix(rel)
    if prefix is None:
        return None
    affected = []
    for entrypoint in entrypoints:
        ep_prefix = course_prefix(entrypoint)
        if ep_prefix and (ep_prefix == prefix or ep_prefix.startswith(prefix + "/")):
            affected.append(entrypoint)
    return affected


def typ_files(root: Path) -> list[str]:
    notes_dir = root / NOTES_DIR
    if not notes_dir.is_dir():
        return []
    return sorted(
        path.relative_to(root).as_posix()
        for path in notes_dir.rglob("*.typ")
        if path.is_file()
    )


def _resolve_typ_ref(current: str, ref: str) -> str | None:
    ref = ref.strip()
    if not ref or ref.startswith("@") or "://" in ref:
        return None
    if ref.startswith("/"):
        joined = ref.lstrip("/")
    else:
        joined = posixpath.join(posixpath.dirname(current), ref)
    resolved = posixpath.normpath(joined)
    if resolved in ("", ".", "..") or resolved.startswith("../"):
        return None
    return resolved


def build_graph(root: Path) -> tuple[list[str], dict[str, set[str]]]:
    """Mappa ogni .typ sotto appunti/ -> .typ che include/importa."""
    files = typ_files(root)
    deps: dict[str, set[str]] = {rel: set() for rel in files}
    for rel in files:
        try:
            text = (root / rel).read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        for ref in IMPORT_RE.findall(text):
            target = _resolve_typ_ref(rel, ref)
            if target and target.endswith(".typ"):
                deps[rel].add(target)
    return files, deps


def _closure(start: str, deps: dict[str, set[str]]) -> set[str]:
    seen: set[str] = set()
    stack = [start]
    while stack:
        current = stack.pop()
        if current in seen:
            continue
        seen.add(current)
        stack.extend(deps.get(current, ()))
    return seen


def entrypoints_and_graph(root: Path) -> tuple[list[str], dict[str, set[str]], list[str]]:
    files, deps = build_graph(root)
    referenced: set[str] = set()
    for targets in deps.values():
        referenced |= targets

    candidates = [rel for rel in files if not is_shared(rel)]
    roots = sorted(rel for rel in candidates if rel not in referenced)

    # File non condivisi non raggiungibili da nessun entrypoint (es. cicli di
    # import): li trattiamo come entrypoint per non perderli.
    reachable: set[str] = set()
    for rel in roots:
        reachable |= _closure(rel, deps)
    roots = sorted(set(roots) | {rel for rel in candidates if rel not in reachable})
    return files, deps, roots


def roots_depending_on(target: str, deps: dict[str, set[str]], roots: list[str]) -> list[str]:
    if target in roots:
        return [target]
    affected = []
    for rel in roots:
        if target in _closure(rel, deps):
            affected.append(rel)
    return sorted(affected)


def _git(root: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-C", str(root), *args],
        text=True,
        capture_output=True,
        check=False,
    )


def rev_exists(root: Path, rev: str) -> bool:
    if not rev or not rev.strip("0"):
        return False
    return _git(root, "rev-parse", "--verify", "--quiet", f"{rev}^{{commit}}").returncode == 0


def diff_names(root: Path, base: str, head: str, statuses: str) -> list[str] | None:
    result = _git(
        root,
        "diff",
        "--name-only",
        "-z",
        "--no-renames",
        f"--diff-filter={statuses}",
        base,
        head,
    )
    if result.returncode != 0:
        return None
    return [name for name in result.stdout.split("\0") if name]


def _warn(plan: BuildPlan, message: str) -> None:
    if message not in plan.warnings:
        plan.warnings.append(message)


def _add(plan: BuildPlan, rel: str, reason: str) -> None:
    if plan.full:
        return
    if rel not in plan.reasons:
        plan.reasons[rel] = reason
        plan.compile.append(rel)


def _full(plan: BuildPlan, entrypoints: list[str], reason: str) -> None:
    plan.full = True
    old_reasons = dict(plan.reasons)
    plan.compile = list(entrypoints)
    plan.reasons = {rel: reason for rel in entrypoints}
    for rel, old_reason in old_reasons.items():
        if rel not in plan.reasons and rel in plan.remove_pdfs:
            plan.reasons[rel] = old_reason


def parse_targets(targets: str | list[str] | tuple[str, ...] | None) -> list[str]:
    """Divide richieste esplicite separate da virgola, punto e virgola o a capo."""
    if not targets:
        return []
    values = [targets] if isinstance(targets, str) else list(targets)
    parsed: list[str] = []
    for value in values:
        for item in re.split(r"[,;\n]+", str(value)):
            item = item.strip()
            if item:
                parsed.append(item)
    return parsed


def _normalize_target(raw: str) -> str:
    value = raw.strip().strip('"').strip("'").replace("\\", "/")
    while value.startswith("./"):
        value = value[2:]
    value = value.lstrip("/")
    return value.rstrip("/")


def _path_in_root(root: Path, path: Path) -> str | None:
    try:
        resolved = path.resolve()
        rel = resolved.relative_to(root.resolve()).as_posix()
    except (OSError, ValueError):
        return None
    return "" if rel == "." else rel


def _target_matches(root: Path, raw: str) -> tuple[list[Path], bool]:
    """Trova i percorsi richiesti; restituisce (percorsi, richiesta_esplicita_file)."""
    cleaned = raw.strip().strip('"').strip("'").replace("\\", "/")
    notes_root = root / NOTES_DIR
    candidates: list[Path] = []

    direct = Path(cleaned).expanduser()
    if direct.is_absolute():
        if direct.exists():
            candidates.append(direct)
    else:
        normalized = _normalize_target(raw)
        if normalized:
            for base in (root, notes_root):
                candidate = base / normalized
                if candidate.exists() and _path_in_root(root, candidate) is not None:
                    resolved = candidate.resolve()
                    if resolved not in candidates:
                        candidates.append(resolved)

    if not candidates:
        normalized = _normalize_target(raw)
        # Permette di indicare solo il nome di una cartella corso, es. "Automi".
        if normalized and "/" not in normalized and notes_root.is_dir():
            wanted = normalized.casefold()
            for path in sorted(notes_root.rglob("*")):
                if not path.is_dir():
                    continue
                rel_parts = path.relative_to(notes_root).parts
                if any(part.startswith(".") for part in rel_parts):
                    continue
                if path.name.casefold() == wanted:
                    candidates.append(path.resolve())

    return candidates, cleaned.endswith(".typ")


def resolve_targets(
    root: Path,
    raw_targets: list[str],
    files: list[str],
    deps: dict[str, set[str]],
    entrypoints: list[str],
) -> list[tuple[str, str]]:
    """Converte file/cartelle richiesti negli entrypoint da compilare."""
    root = root.resolve()
    root_set = set(entrypoints)
    selected: dict[str, str] = {}
    errors: list[str] = []

    for raw in raw_targets:
        matches, _ = _target_matches(root, raw)
        if not matches:
            errors.append(f"`{raw}`: percorso o cartella non trovato")
            continue
        for match in matches:
            rel = _path_in_root(root, match)
            if rel is None:
                errors.append(f"`{raw}`: il percorso è fuori dalla repository")
                continue
            chosen: list[str] = []
            if match.is_dir():
                prefix = rel.rstrip("/")
                if prefix in ("", NOTES_DIR):
                    chosen = list(entrypoints)
                else:
                    chosen = [
                        ep for ep in entrypoints if ep == prefix or ep.startswith(prefix + "/")
                    ]
                if not chosen:
                    errors.append(f"`{raw}`: nessun entrypoint .typ in questa cartella")
                    continue
            elif match.is_file():
                target_rel = rel
                if target_rel.lower().endswith(".pdf"):
                    typ_path = match.with_suffix(".typ")
                    typ_rel = _path_in_root(root, typ_path) if typ_path.is_file() else None
                    if typ_rel is None:
                        errors.append(f"`{raw}`: PDF senza il corrispondente .typ")
                        continue
                    target_rel = typ_rel
                if target_rel.endswith(".typ"):
                    if target_rel in root_set:
                        chosen = [target_rel]
                    else:
                        chosen = roots_depending_on(target_rel, deps, entrypoints)
                    if not chosen:
                        if target_rel not in files:
                            errors.append(f"`{raw}`: file .typ non trovato nella repository")
                        else:
                            errors.append(
                                f"`{raw}`: nessun entrypoint include o importa questo file"
                            )
                        continue
                else:
                    if target_rel.lower().endswith(SKIPPED_SUFFIXES):
                        errors.append(f"`{raw}`: non è un sorgente o un asset Typst")
                        continue
                    affected = entrypoints_for_asset(target_rel, entrypoints)
                    if affected is None:
                        errors.append(f"`{raw}`: asset condiviso non associato a un corso")
                        continue
                    if not affected:
                        errors.append(f"`{raw}`: nessun entrypoint nel corso di questo asset")
                        continue
                    chosen = affected
            else:
                errors.append(f"`{raw}`: percorso non valido")
                continue
            reason = f"richiesta esplicita: {raw.strip()}"
            for ep in chosen:
                selected.setdefault(ep, reason)

    if errors:
        raise TargetError("\n".join(errors))
    return list(selected.items())


def make_plan(
    root: Path,
    base: str | None = None,
    head: str | None = None,
    force_all: bool = False,
    targets: str | list[str] | tuple[str, ...] | None = None,
) -> BuildPlan:
    root = root.resolve()
    plan = BuildPlan()
    files, deps, entrypoints = entrypoints_and_graph(root)
    root_set = set(entrypoints)
    target_list = parse_targets(targets)

    if force_all and target_list:
        raise TargetError("--all e --targets non possono essere usati insieme")

    if force_all:
        _full(plan, entrypoints, "ricompilazione forzata")
    elif target_list:
        for rel, reason in resolve_targets(root, target_list, files, deps, entrypoints):
            _add(plan, rel, reason)
    elif base or head:
        if not (base and head):
            _warn(
                plan,
                "intervallo Git incompleto: servono sia --base sia --head; "
                "nessuna compilazione automatica",
            )
        elif not (rev_exists(root, base) and rev_exists(root, head)):
            # Primo push, branch nuovo, history shallow o force push: NON ricompilare
            # tutto, altrimenti i sorgenti Typst vecchi/incompatibili bloccherebbero
            # il push. Si compila solo su richiesta esplicita.
            _warn(
                plan,
                "intervallo Git non disponibile (primo push, nuovo branch o history "
                "incompleta): nessuna compilazione automatica; usa targets o force_all "
                "per compilare i file richiesti",
            )
        else:
            changed = diff_names(root, base, head, "ACMR")
            deleted = diff_names(root, base, head, "D")
            if changed is None or deleted is None:
                _warn(plan, "git diff non riuscito: nessuna compilazione automatica")
            else:
                for rel in deleted:
                    if rel.lower().endswith(SKIPPED_SUFFIXES):
                        continue
                    if rel.endswith(".typ"):
                        depends = roots_depending_on(rel, deps, entrypoints)
                        if rel.startswith(f"{NOTES_DIR}/") and is_shared(rel):
                            if depends:
                                for ep in depends:
                                    _add(plan, ep, f"file condiviso eliminato: {rel}")
                            else:
                                _warn(
                                    plan,
                                    f"file condiviso eliminato senza entrypoint che lo "
                                    f"importano: {rel}; nessuna compilazione automatica",
                                )
                        elif depends:
                            for ep in depends:
                                _add(plan, ep, f"dipendenza eliminata: {rel}")
                        elif rel.startswith(f"{NOTES_DIR}/"):
                            pdf_rel = f"{rel[:-4]}.pdf"
                            plan.remove_pdfs.append(pdf_rel)
                            plan.reasons.setdefault(pdf_rel, f"sorgente eliminato: {rel}")
                    elif rel.startswith(f"{NOTES_DIR}/"):
                        if rel.endswith(".pdf"):
                            continue
                        affected = entrypoints_for_asset(rel, entrypoints)
                        if affected is None:
                            _full(plan, entrypoints, f"asset condiviso eliminato: {rel}")
                        else:
                            for ep in affected:
                                _add(plan, ep, f"asset del corso modificato/eliminato: {rel}")

                for rel in changed:
                    if rel.lower().endswith(SKIPPED_SUFFIXES):
                        continue
                    if rel.endswith(".typ"):
                        depends = roots_depending_on(rel, deps, entrypoints)
                        if rel.startswith(f"{NOTES_DIR}/") and is_shared(rel):
                            if depends:
                                for ep in depends:
                                    _add(plan, ep, f"file condiviso modificato: {rel}")
                            else:
                                _warn(
                                    plan,
                                    f"file condiviso modificato senza entrypoint che lo "
                                    f"importano: {rel}; nessuna compilazione automatica",
                                )
                        elif rel in root_set:
                            if (root / rel).is_file():
                                _add(plan, rel, "sorgente modificato")
                        elif depends:
                            for ep in depends:
                                _add(plan, ep, f"dipendenza modificata: {rel}")
                        elif rel.startswith(f"{NOTES_DIR}/") and (root / rel).is_file():
                            _add(plan, rel, "sorgente modificato")
                    elif rel.startswith(f"{NOTES_DIR}/"):
                        if rel.endswith(".pdf"):
                            continue
                        affected = entrypoints_for_asset(rel, entrypoints)
                        if affected is None:
                            _full(plan, entrypoints, f"asset condiviso modificato: {rel}")
                        else:
                            for ep in affected:
                                _add(plan, ep, f"asset del corso modificato: {rel}")
    else:
        # Invocazione locale senza intervallo Git: recupera gli entrypoint senza PDF.
        for rel in entrypoints:
            if rel not in plan.reasons and not (root / f"{rel[:-4]}.pdf").is_file():
                _add(plan, rel, "PDF mancante")

    # Pulizia finale: compila solo entrypoint esistenti; rimuovi solo PDF orfani.
    plan.compile = sorted(
        rel for rel in dict.fromkeys(plan.compile) if rel in root_set and (root / rel).is_file()
    )
    plan.remove_pdfs = sorted(
        rel
        for rel in dict.fromkeys(plan.remove_pdfs)
        if (root / rel).exists() and not (root / f"{rel[:-4]}.typ").exists()
    )
    plan.reasons = {
        rel: reason
        for rel, reason in plan.reasons.items()
        if rel in plan.compile or rel in plan.remove_pdfs
    }
    return plan


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=default_root(), help="radice del repository")
    parser.add_argument("--base", help="commit/ref di partenza (escluso)")
    parser.add_argument("--head", help="commit/ref di arrivo (incluso)")
    parser.add_argument("--all", action="store_true", help="ricompila tutti gli entrypoint")
    parser.add_argument(
        "--targets",
        action="append",
        help="file, cartella o elenco separato da virgole da compilare (ripetibile)",
    )
    args = parser.parse_args()

    try:
        plan = make_plan(
            args.root,
            args.base,
            args.head,
            force_all=args.all,
            targets=args.targets,
        )
    except TargetError as exc:
        parser.error(str(exc))
    print(
        json.dumps(
            {
                "full": plan.full,
                "compile": plan.compile,
                "remove_pdfs": plan.remove_pdfs,
                "reasons": plan.reasons,
                "warnings": plan.warnings,
            },
            ensure_ascii=False,
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
