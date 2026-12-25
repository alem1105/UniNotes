#!/usr/bin/env python3
"""Regole comuni per la gerarchia degli appunti.

Struttura consigliata sotto `appunti/`:

    appunti/
    ├── _shared.typ                       # file condivisi facoltativi
    ├── Triennale/
    │   ├── Primo Anno/
    │   │   └── <Corso>/...
    │   ├── Secondo Anno/
    │   │   └── <Corso>/...
    │   └── Terzo Anno/
    │       └── <Corso>/...
    └── Magistrale/
        └── <Corso>/...                   # eventualmente Magistrale/<Anno>/<Corso>

Le cartelle di primo livello diverse da `Triennale` e `Magistrale` restano supportate
come `Altri appunti`, così i vecchi appunti continuano a funzionare finché non vengono
spostati nella nuova struttura.
"""

from __future__ import annotations

from dataclasses import dataclass
from pathlib import PurePosixPath

NOTES_DIR = "appunti"
DEGREES = ("Triennale", "Magistrale")
YEARS = ("Primo Anno", "Secondo Anno", "Terzo Anno")
FALLBACK_DEGREE = "Altri appunti"
GENERAL_COURSE = "Generale"

_DEGREE_KEYS = {
    "triennale": "Triennale",
    "magistrale": "Magistrale",
}

_YEAR_KEYS = {
    "primo anno": "Primo Anno",
    "primo": "Primo Anno",
    "1 anno": "Primo Anno",
    "1": "Primo Anno",
    "secondo anno": "Secondo Anno",
    "secondo": "Secondo Anno",
    "2 anno": "Secondo Anno",
    "2": "Secondo Anno",
    "terzo anno": "Terzo Anno",
    "terzo": "Terzo Anno",
    "3 anno": "Terzo Anno",
    "3": "Terzo Anno",
}


def _key(value: str) -> str:
    return " ".join(value.strip().casefold().replace("°", "").split())


def canonical_degree(value: str) -> str | None:
    return _DEGREE_KEYS.get(_key(value))


def canonical_year(value: str) -> str | None:
    return _YEAR_KEYS.get(_key(value))


@dataclass(frozen=True)
class Category:
    degree: str
    year: str
    course: str
    prefix: str


def categorize_file(rel: str) -> Category | None:
    """Restituisce la categoria di un file sotto `appunti/`, o None se è condiviso.

    `rel` è il percorso relativo alla radice della repository, con `/` come separatore.
    Per i file direttamente in `appunti/` o dentro cartelle che iniziano con `_` o `.`
    restituisce None (file condivisi o non pubblicati).
    """
    parts = PurePosixPath(rel).parts
    if not parts or parts[0] != NOTES_DIR:
        return None
    dirs = parts[1:-1]
    if not dirs or any(part.startswith(("_", ".")) for part in dirs):
        return None

    first = dirs[0]
    degree = canonical_degree(first)
    if degree is None:
        return Category(
            degree=FALLBACK_DEGREE,
            year="",
            course=first,
            prefix=f"{NOTES_DIR}/{first}",
        )

    prefix_parts = [first]
    if len(dirs) >= 2:
        year = canonical_year(dirs[1])
        if year is not None:
            prefix_parts.append(dirs[1])
            course = dirs[2] if len(dirs) >= 3 else GENERAL_COURSE
            if len(dirs) >= 3:
                prefix_parts.append(dirs[2])
            return Category(
                degree=degree,
                year=year,
                course=course,
                prefix=f"{NOTES_DIR}/{'/'.join(prefix_parts)}",
            )
        prefix_parts.append(dirs[1])
        return Category(
            degree=degree,
            year="",
            course=dirs[1],
            prefix=f"{NOTES_DIR}/{'/'.join(prefix_parts)}",
        )

    return Category(
        degree=degree,
        year="",
        course=GENERAL_COURSE,
        prefix=f"{NOTES_DIR}/{first}",
    )


def degree_sort_key(degree: str) -> tuple[int, str]:
    if degree in DEGREES:
        return (DEGREES.index(degree), "")
    if degree == FALLBACK_DEGREE:
        return (len(DEGREES), "")
    return (len(DEGREES) + 1, degree.casefold())


def year_sort_key(year: str) -> tuple[int, str]:
    if year in YEARS:
        return (YEARS.index(year), "")
    if not year:
        return (-1, "")
    return (len(YEARS), year.casefold())
