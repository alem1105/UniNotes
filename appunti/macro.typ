#import "@preview/showybox:2.0.4": showybox

#let para(titolo) = [#strong[#smallcaps(titolo).]#h(1em, weak: true)]


#let box(titolo, testo) = [
  #showybox(
  title-style: (
    color: green.darken(50%),
    weight: "bold",
    align: center,
    sep-thickness: 0pt
  ),
  frame: (
    border-color: green,
    title-color: green.lighten(80%),
    body-color: white,
    thickness: (left: 1pt, rest: 0pt),
    radius: 0pt,
  ),
  title: [#strong(titolo)],
  [
    #text(testo)
  ],
)
]

