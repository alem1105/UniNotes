#import "@preview/showybox:2.0.4": showybox

= Big Data Infrastructure
We need to accept that an infinitely fast and reliable machine doesn't exists. At large scale everything fails and we can't avoid that but we can build systems that survive. 

Big Data systems exist because data volumes exceed what any single machines can store or process, for example:
- *Web-scale crawls*: hundred of billions of pages with petabytes of raw HTML.
- *Log and telemetry data*
- *Scientific and enterprise data*

== Why Scale Out?
Data volumes have grown faster than the capacity of any individual machine.

#image("img/graf1.jpeg")

So doubling the disk capacity every few years is useless when the data volumes keep doubling every few months. Another problem is that some workloads generate data faster than a single disk can even write.

Every single machine, no matter how powerful it is, has physical limits:
- *CPU*: finite cores per socket, finite sockets per motherboard.
- *RAM*: finite DIMM slots, finite addressable memory per machine.
- *Disk*: finite drive bays, finite I/O bandwidth per controller.
- *Network*: finite NIC bandwidth in and out of one box.

Even if we build a _big_ machine, that machine will still be bounded, it just moves the limits but doesn't delete them.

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
  title: [*Vertical Scaling*],
  [
    Vertical scaling means making a single machine bigger:
    - Add more CPU, more RAM, faster/larger disks in the *same* node.
    - The software often requires no changes, the machine just does more.
    - Conceptually: one bigger box instead of many small ones.
  ],
)

The main question with vertical scaling is not whether this works but _how far we can go with this_ and _at what cost_.