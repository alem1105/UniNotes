// ============================================================================
//  Lecture notes in LaTeX "book" style — Typst template library (English)
// ----------------------------------------------------------------------------
//  Exports:
//    book(...)                 global settings, cover, contents, page layout
//    theorem, proposition, lemma, corollary, definition, example,
//    remark, exercise          numbered per chapter (referenceable)
//    proof, solution           proofs/solutions with QED
//    figure, table             LaTeX booktabs-style figures and tables
//    paragraph                 run-in paragraph title (like \paragraph)
//    callout                   highlighted box for important notes
//    unnumbered-chapter        unnumbered chapter (like \chapter*)
//    unnumbered-equation       centered display equation without a number
//
//  The fonts used by the template (New Computer Modern and New Computer Modern
//  Math) are included in Typst 0.15.1; DejaVu Sans Mono, also included in
//  Typst as a standard monospaced font, is used for code.
// ============================================================================

// ----------------------------------------------------------------------------
//  Colours and internal constants
// ----------------------------------------------------------------------------
#let accent = rgb("#23395d")
#let _muted = luma(105)
// Keep references to Typst's built-in figure/table functions: the template
// exports its own functions named `figure` and `table` below.
#let _typst-figure = figure
#let _typst-table = table
#let _typst-label = label
#let _env-kinds = (
  "theorem",
  "proposition",
  "lemma",
  "corollary",
  "definition",
  "example",
  "remark",
  "exercise",
)
// Figures and tables are numbered per chapter as well, like LaTeX book.
#let _float-kinds = (image, _typst-table)

// ----------------------------------------------------------------------------
//  Environment numbering: chapter.number
// ----------------------------------------------------------------------------
#let _chapter-numbering(n) = context {
  let nums = counter(heading).get()
  let ch = if nums.len() > 0 { nums.first() } else { 0 }
  [#ch.#n]
}

// ----------------------------------------------------------------------------
//  Minimal cover: course, title, author name and surname
// ----------------------------------------------------------------------------
#let _cover(title, course, author, date, font-size) = {
  set align(center)
  set par(justify: false, first-line-indent: 0pt, leading: 0.55em)
  set text(hyphenate: false)
  block(width: 100%, height: 100%, above: 0pt, below: 0pt, breakable: false)[
    #v(3.4cm)
    #if course != none {
      text(size: font-size + 1pt, tracking: 0.14em)[#upper(course)]
    }
    #v(1.5em)
    #line(length: 26%, stroke: 0.5pt + luma(95))
    #v(1.1em)
    #text(size: font-size * 2.55, weight: 700)[#title]
    #v(1.1em)
    #line(length: 26%, stroke: 0.5pt + luma(95))
    #v(1fr)
    #text(size: font-size + 2.5pt)[#author]
    #if date != none {
      v(0.45em)
      text(size: font-size, fill: _muted)[#date]
    }
    #v(2.2cm)
  ]
}

// ----------------------------------------------------------------------------
//  Numbered environments (custom figure kinds: referenceable with @)
// ----------------------------------------------------------------------------
#let _env-heading(it) = context {
  let nums = counter(heading).get()
  let ch = if nums.len() > 0 { nums.first() } else { 0 }
  let n = it.counter.get().first()
  let cap = if it.caption != none { it.caption.body } else { none }
  [#it.supplement #ch.#n#if cap != none [ (#cap)]]
}

#let _render-env(it, italic: false, runin: false) = {
  let head = _env-heading(it)
  if runin {
    block(width: 100%, above: 1em, below: 1em)[
      #set align(left)
      #text(weight: 700, head) #h(0.5em) #it.body
    ]
  } else {
    block(width: 100%, above: 1.05em, below: 1.05em)[
      #set align(left)
      #text(weight: 700, head)
      #v(0.32em, weak: false)
      #if italic { emph(it.body) } else { it.body }
    ]
  }
}

#let _numbered-env(kind, label-text, body, name: none, label: none) = {
  let f = _typst-figure(
    body,
    kind: kind,
    supplement: label-text,
    numbering: _chapter-numbering,
    caption: name,
  )
  if label != none { [#f #_typst-label(label)] } else { f }
}

#let theorem(name: none, label: none, body) = _numbered-env("theorem", [Theorem], body, name: name, label: label)
#let proposition(name: none, label: none, body) = _numbered-env("proposition", [Proposition], body, name: name, label: label)
#let lemma(name: none, label: none, body) = _numbered-env("lemma", [Lemma], body, name: name, label: label)
#let corollary(name: none, label: none, body) = _numbered-env("corollary", [Corollary], body, name: name, label: label)
#let definition(name: none, label: none, body) = _numbered-env("definition", [Definition], body, name: name, label: label)
#let example(name: none, label: none, body) = _numbered-env("example", [Example], body, name: name, label: label)
#let remark(name: none, label: none, body) = _numbered-env("remark", [Remark], body, name: name, label: label)
#let exercise(name: none, label: none, body) = _numbered-env("exercise", [Exercise], body, name: name, label: label)

// ----------------------------------------------------------------------------
//  Proofs and solutions (amsthm-style QED)
// ----------------------------------------------------------------------------
#let _qed = box(width: 0.6em, height: 0.6em, stroke: 0.55pt + black, inset: 0pt)

#let proof(name: none, body) = {
  let head = if name == none { [Proof.] } else { [Proof #name.] }
  block(width: 100%, above: 1em, below: 1em)[
    #emph(head) #h(0.45em) #body #h(1fr) #_qed
  ]
}

#let solution(name: none, body) = {
  let head = if name == none { [Solution.] } else { [Solution #name.] }
  block(width: 100%, above: 1em, below: 1em)[
    #emph(head) #h(0.45em) #body #h(1fr) #_qed
  ]
}

// ----------------------------------------------------------------------------
//  Figures and tables
// ----------------------------------------------------------------------------
#let figure(content, caption: none, label: none, position: none) = {
  let f = _typst-figure(
    content,
    caption: caption,
    kind: image,
    supplement: [Figure],
    numbering: _chapter-numbering,
    placement: position,
  )
  if label != none { [#f #_typst-label(label)] } else { f }
}

#let table(
  columns: none,
  headers: (),
  rows: (),
  caption: none,
  label: none,
  position: none,
  alignment: left + top,
) = {
  let cols = columns
  if cols == none {
    let first = if headers.len() > 0 {
      headers
    } else if rows.len() > 0 {
      rows.first()
    } else {
      ()
    }
    cols = first.len()
  }

  // Booktabs-style horizontal rules: thick, medium, thick.
  let children = ()
  children.push(_typst-table.hline(stroke: 1pt + black))
  if headers.len() > 0 {
    children.push(_typst-table.header(..headers.map(c => text(weight: 700, c))))
    children.push(_typst-table.hline(stroke: 0.55pt + black))
  }
  for r in rows {
    for c in r {
      children.push(c)
    }
  }
  children.push(_typst-table.hline(stroke: 1pt + black))

  let t = _typst-table(
    columns: cols,
    align: alignment,
    inset: (x: 0.65em, y: 0.52em),
    stroke: none,
    ..children,
  )
  let f = _typst-figure(
    t,
    caption: caption,
    kind: _typst-table,
    supplement: [Table],
    numbering: _chapter-numbering,
    placement: position,
  )
  if label != none { [#f #_typst-label(label)] } else { f }
}

// ----------------------------------------------------------------------------
//  Run-in paragraph with bold title (LaTeX \paragraph style)
// ----------------------------------------------------------------------------
#let paragraph(title, body) = {
  block(width: 100%, above: 1.05em, below: 0.75em)[
    #text(weight: 700)[#title] #h(0.55em) #body
  ]
}

// ----------------------------------------------------------------------------
//  Highlighted callout box (for important notes, key formulas, ...)
// ----------------------------------------------------------------------------
#let callout(title: none, color: accent, body) = {
  block(
    width: 100%,
    above: 1.15em,
    below: 1.15em,
    fill: color.lighten(88%),
    stroke: (left: 2.2pt + color),
    inset: (left: 0.9em, right: 0.8em, top: 0.75em, bottom: 0.75em),
    radius: 2pt,
  )[
    #if title != none {
      text(weight: 700, fill: color.darken(10%))[#title]
      v(0.28em, weak: false)
    }
    #body
  ]
}

// ----------------------------------------------------------------------------
//  Unnumbered display equation (centered formula without a number)
// ----------------------------------------------------------------------------
#let unnumbered-equation(body) = math.equation(
  block: true,
  numbering: none,
  body,
)

// ----------------------------------------------------------------------------
//  Unnumbered chapter (LaTeX \chapter*)
// ----------------------------------------------------------------------------
#let unnumbered-chapter(title) = heading(
  level: 1,
  numbering: none,
  outlined: true,
  title,
)

// ----------------------------------------------------------------------------
//  Main template function
// ----------------------------------------------------------------------------
#let book(
  title: none,
  course: none,
  author: none,
  date: none,
  toc: true,
  toc-depth: 3,
  twoside: true,
  paper: "a4",
  font-size: 10.5pt,
  body,
) = {
  // PDF metadata
  set document(
    title: if type(title) == str { title } else { none },
    author: if type(author) == str { (author,) } else { () },
  )

  // --------------------------------------------------------------------------
  //  Text, paragraphs, mathematics
  // --------------------------------------------------------------------------
  set text(
    font: "New Computer Modern",
    size: font-size,
    lang: "en",
    region: "US",
    hyphenate: true,
    ligatures: true,
  )
  set par(
    justify: true,
    leading: 0.65em,
    spacing: 0.75em,
    first-line-indent: (amount: 1.5em, all: false),
  )
  // Table cells are not justified: avoids huge gaps in narrow cells.
  show _typst-table.cell: set par(justify: false)
  show math.equation: set text(font: "New Computer Modern Math")
  set math.equation(
    numbering: (n) => context {
      let nums = counter(heading).get()
      let ch = if nums.len() > 0 { nums.first() } else { 0 }
      [(#ch.#n)]
    },
  )
  show raw: set text(
    font: "DejaVu Sans Mono",
    size: font-size - 2.5pt,
  )

  // Code blocks: light box with a side bar
  show raw.where(block: true): it => block(
    width: 100%,
    fill: luma(247),
    stroke: (left: 2pt + luma(180)),
    inset: (left: 0.8em, right: 0.8em, top: 0.55em, bottom: 0.55em),
    radius: 2pt,
    above: 1.1em,
    below: 1.1em,
  )[
    #set par(first-line-indent: 0pt, justify: false, leading: 0.58em)
    #it
  ]

  // Lists and term lists: accent-coloured markers, indentation and spacing
  // consistent with the rest of the document.
  set list(
    marker: (
      text(fill: accent)[•],
      text(fill: accent)[–],
      text(fill: accent, "*"),
    ),
    indent: 0.9em,
    body-indent: 0.55em,
    spacing: 0.65em,
    marker-align: end,
  )
  set enum(
    numbering: n => text(fill: accent, weight: 700)[#n.],
    indent: 0.9em,
    body-indent: 0.55em,
    spacing: 0.65em,
    number-align: end,
  )
  show list: set par(leading: 0.45em)
  show enum: set par(leading: 0.45em)
  show terms: it => block(
    width: 100%,
    inset: (left: 0.9em),
    above: 0.65em,
    below: 0.65em,
  )[
    #set par(leading: 0.45em)
    #grid(
      columns: (auto, 1fr),
      column-gutter: 0.65em,
      row-gutter: 0.65em,
      align: left + top,
      ..it.children.map(c => (strong[#c.term:], c.description)).flatten(),
    )
  ]

  // Links and citations in the accent colour
  show link: set text(fill: accent)
  show cite: set text(fill: accent)

  // References to figures, tables and equations are computed from the
  // target element's location (not the reference's), so the chapter number
  // stays correct across chapters or before the target chapter.
  show ref: it => {
    let el = it.element
    let num = none
    if el != none and it.form == "normal" {
      let h = counter(heading).at(el.location())
      let ch = if h.len() > 0 { h.first() } else { 0 }
      if el.func() == _typst-figure {
        let n = el.counter.at(el.location()).first()
        num = [#el.supplement #ch.#n]
      } else if el.func() == math.equation {
        let n = counter(math.equation).at(el.location()).first()
        num = [Equation (#ch.#n)]
      }
    }
    if num != none {
      link(el.location(), text(fill: accent, num))
    } else {
      [#set text(fill: accent)
      #it]
    }
  }

  // Figure and table captions
  show _typst-figure.caption: set text(size: font-size - 1pt)
  show _typst-figure.where(kind: _typst-table): set _typst-figure.caption(position: top)

  // --------------------------------------------------------------------------
  //  Proofs, definitions, ... (amsthm style)
  // --------------------------------------------------------------------------
  show _typst-figure.where(kind: "theorem"): it => _render-env(it, italic: true)
  show _typst-figure.where(kind: "proposition"): it => _render-env(it, italic: true)
  show _typst-figure.where(kind: "lemma"): it => _render-env(it, italic: true)
  show _typst-figure.where(kind: "corollary"): it => _render-env(it, italic: true)
  show _typst-figure.where(kind: "definition"): it => _render-env(it)
  show _typst-figure.where(kind: "example"): it => _render-env(it)
  show _typst-figure.where(kind: "remark"): it => _render-env(it, runin: true)
  show _typst-figure.where(kind: "exercise"): it => _render-env(it)

  // --------------------------------------------------------------------------
  //  Headings: chapters, sections, subsections (LaTeX book style)
  // --------------------------------------------------------------------------
  set heading(
    numbering: (..nums) => if nums.len() <= 3 {
      numbering("1.1.1", ..nums)
    } else {
      none
    },
  )

  show heading.where(level: 1): it => {
    pagebreak(weak: true)

    // Environment, figure, table and equation counters reset at each chapter.
    for kind in _env-kinds + _float-kinds {
      counter(_typst-figure.where(kind: kind)).update(0)
    }
    counter(math.equation).update(0)

    if it.numbering == none {
      block(width: 100%, above: 0pt, below: 1.5em)[
        #set align(left)
        #set par(justify: false, first-line-indent: 0pt)
        #set text(hyphenate: false)
        #text(size: font-size * 2.25, weight: 700)[#it.body]
      ]
    } else {
      context {
        let n = counter(heading).display("1")
        block(width: 100%, above: 0pt, below: 1.5em)[
          #set align(left)
          #set par(justify: false, first-line-indent: 0pt)
          #set text(hyphenate: false)
          #text(size: font-size * 1.8, weight: 700)[Chapter #n]
          #v(0.35em)
          #text(size: font-size * 2.25, weight: 700)[#it.body]
        ]
      }
    }
  }

  show heading.where(level: 2): it => {
    block(width: 100%, above: 1.9em, below: 0.85em)[
      #set align(left)
      #set par(justify: false, first-line-indent: 0pt)
      #set text(hyphenate: false)
      #text(size: font-size * 1.35, weight: 700)[
        #context counter(heading).display(it.numbering)
        #h(0.7em)
        #it.body
      ]
    ]
  }

  show heading.where(level: 3): it => {
    block(width: 100%, above: 1.45em, below: 0.65em)[
      #set align(left)
      #set par(justify: false, first-line-indent: 0pt)
      #set text(hyphenate: false)
      #text(size: font-size * 1.14, weight: 700)[
        #context counter(heading).display(it.numbering)
        #h(0.65em)
        #it.body
      ]
    ]
  }

  show heading.where(level: 4): it => {
    block(width: 100%, above: 1.25em, below: 0.55em)[
      #set align(left)
      #set par(justify: false, first-line-indent: 0pt)
      #set text(hyphenate: false)
      #text(size: font-size, weight: 700)[#it.body]
    ]
  }

  // Contents: bold chapter entries, indented sections and airier spacing;
  // leader dots stay light and unobtrusive.
  show outline.entry: it => {
    let lvl = it.level
    let dest = it.element.location()
    let title = if it.prefix() == none {
      it.body()
    } else {
      [#it.prefix()#h(0.65em)#it.body()]
    }
    block(
      width: 100%,
      above: if lvl == 1 { 1.2em } else if lvl == 2 { 0.5em } else { 0.10em },
      below: if lvl == 1 { 0.34em } else if lvl == 2 { 0.12em } else { 0.08em },
    )[
      #set par(justify: false, first-line-indent: 0pt, leading: 0.58em)
      #link(dest)[
        #set text(fill: black)
        #it.indented(
          none,
          [
            #if lvl == 1 { strong(title) } else { title }#h(0.45em)#box(width: 1fr, text(fill: luma(135), it.fill))#h(0.4em)#if lvl == 1 { strong(it.page()) } else { it.page() }
          ],
        )
      ]
    ]
  }

  // --------------------------------------------------------------------------
  //  Running headers and footers (fancyhdr / book style)
  // --------------------------------------------------------------------------
  let running-header = context {
    let p = here().page()
    let current-chapter = none
    let current-section = none
    let chapter-starts-here = false

    for h in query(heading) {
      if h.location().page() > p { break }
      if h.level == 1 {
        current-chapter = h.body
        current-section = none
        if h.location().page() == p { chapter-starts-here = true }
      } else if h.level == 2 {
        current-section = h.body
      }
    }

    // Chapter-opening pages (and pages without a chapter): no header.
    if current-chapter == none or chapter-starts-here {
      none
    } else {
      let side = if twoside and calc.even(here().page()) { "even" } else { "odd" }
      let title = if side == "even" {
        current-chapter
      } else if current-section != none {
        current-section
      } else {
        current-chapter
      }

      let page-number = context {
        set text(style: "normal", weight: 450)
        counter(page).display()
      }
      let running-title = text(style: "italic", fill: luma(45))[#upper(title)]

      set text(size: font-size - 1.5pt)
      let row = if side == "even" {
        grid(
          columns: (auto, 1fr),
          column-gutter: 1.2em,
          align: (left + horizon, right + horizon),
          page-number,
          running-title,
        )
      } else {
        grid(
          columns: (1fr, auto),
          column-gutter: 1.2em,
          align: (left + horizon, right + horizon),
          running-title,
          page-number,
        )
      }
      stack(
        dir: ttb,
        spacing: 0.35em,
        row,
        line(length: 100%, stroke: 0.35pt + luma(130)),
      )
    }
  }

  let page-footer = context {
    let p = here().page()
    let plain = query(heading.where(level: 1)).any(h => h.location().page() == p)
    if plain {
      set text(size: font-size - 0.5pt)
      align(center)[#counter(page).display()]
    } else {
      none
    }
  }

  set page(
    paper: paper,
    margin: if twoside {
      (top: 2.6cm, bottom: 2.6cm, inside: 2.7cm, outside: 2.3cm)
    } else {
      (top: 2.6cm, bottom: 2.6cm, left: 2.6cm, right: 2.6cm)
    },
    columns: 1,
    header: running-header,
    footer: page-footer,
    numbering: none,
  )

  // --------------------------------------------------------------------------
  //  Cover
  // --------------------------------------------------------------------------
  _cover(title, course, author, date, font-size)

  // After the cover: continue on an odd (recto) page when twoside.
  if twoside {
    pagebreak(to: "odd", weak: true)
  } else {
    pagebreak(weak: true)
  }

  // --------------------------------------------------------------------------
  //  Contents (roman numbering) and switch to the main matter
  // --------------------------------------------------------------------------
  if toc {
    counter(page).update(1)
    set page(numbering: "i", header: running-header, footer: page-footer)
    outline(title: [Contents], depth: toc-depth, indent: auto)

    // Main matter starts on an odd page with arabic numbering.
    if twoside {
      set page(header: none, footer: none, numbering: none)
      pagebreak(to: "odd", weak: true)
    } else {
      pagebreak(weak: true)
    }
  }

  counter(page).update(1)
  set page(numbering: "1", header: running-header, footer: page-footer)

  // --------------------------------------------------------------------------
  //  Content
  // --------------------------------------------------------------------------
  body
}
