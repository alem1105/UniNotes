#import "@preview/ilm:3.1.0": *

#set text(lang: "en")

#show: ilm.with(
  paper-size: "a4",
  title: [#upper("Big Data Computing")],
  authors: "Alessio Marini",
)

#set par(
  justify: true,
  first-line-indent: 1.5em,
  leading: 0.65em,
  spacing: 1em,
)

#show heading: set par(justify: false)
#show heading: set text(hyphenate: false)

#set text(font: ("New Computer Modern"))
#show math.equation: set text(font: ("New Computer Modern Math"))
#show raw: set text(font: "New Computer Modern Mono", size: 1em)

#set table(inset: 0% + 5pt, stroke: 1pt + black)
#show table.cell.where(y: 0): it => table.cell(inset: 0% + 5pt, it.body)

#cover-page()

#include "les1.typ"