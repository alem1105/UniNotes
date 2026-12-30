#import "@preview/showybox:2.0.4": showybox
#import "@preview/ilm:3.1.0": upper, smallcaps
#import "../../macro.typ": *

= #smallcaps("Big Data Infrastructure")
We need to accept that an infinitely fast and reliable machine doesn't exists. At large scale everything fails and we can't avoid that but we can build systems that survive. 

Big Data systems exist because data volumes exceed what any single machines can store or process, for example:
- *Web-scale crawls*: hundred of billions of pages with petabytes of raw HTML.
- *Log and telemetry data*
- *Scientific and enterprise data*

== #smallcaps("Why Scale Out?")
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

The main question with vertical scaling is not whether this works but _how far we can go with this_ and _at what cost_. In fact _high-end_ hardware does not scale linearly in price:

#figure(
  caption: [Hardware scaling.],
  table(
    columns: (auto, auto, auto),
    inset: (x: 8pt, y: 5pt),
    align: (left, center, center),
    stroke: none,

    table.hline(stroke: 1.2pt),
    table.header(
      [*Configuration*], [*Relative Capacity*], [*Relative Cost*],
    ),
    table.hline(stroke: 0.6pt),

    [Commodity Server], [1x], [1x],
    [High-end Server], [4x], [$tilde$10x+],
    [Top-of-line mainframe-class], [16x], [$tilde$100x+],

    table.hline(stroke: 1.2pt), // bottomrule
  ),
)

So at a certain point, doubling the capacity can cost far more than double and more than that, vertical scaling eventually hits *physical limits*:
- Motherboards have a fixed maximum number of CPU sockets and DIMM slots.
- A single machine has a single power/cooling envelope.
- At some point, no amount of money buys a bigger single machine for a given workload.

We can say that _vertical scaling buys time_ but it is not a long-term strategy.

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
  title: [*Horizontal Scaling*],
  [
    Horizontal Scaling ("scale out") neabs adding _more machines_, not bigger ones:
    - A workload is spread across many independent nodes.
    - Each node is relatively modest in capability.
    - Capacity grows by adding nodes to a cluster, not by upgrading any single node.

    *This* is the foundational strategy behing all big data systems.
  ],
)

#figure(
  caption: [Vertical vs. Horizontal Scaling],
  table(
    columns: (auto, auto, auto),
    inset: (x: 8pt, y: 5pt),
    align: (left, center, center),
    stroke: none,

    table.hline(stroke: 1.2pt),
    table.header(
      [*Aspect*], [*Vertical (Scale Up)*], [*Horizontal (Scale Out)*],
    ),
    table.hline(stroke: 0.6pt),

    [*Approach*], [Bigger single machine], [More machines],
    [*Ceiling*], [Hard physical limit], [Effectively unbounded],
    [*Cost growth*], [Superlinear at high end], [Roughly linear (commodity HW)],
    [*Failure handling*], [Hardware Reliability], [Software-level fault tolerance],
    [*Complexity*], [Low - same software model], [High - distributed coordination],

    table.hline(stroke: 1.2pt), // bottomrule
  ),
)

At cluster scale we need to stop to think about hardware failures as an edge case:
- With thousands of disks, *some disks is failing right now*, statistically speaking.
- Networks partition, machines crash, racks lose power.
- A system designed assuming "failures are rare" will fail constantly in production at this scale.

So we need to treate failures as a routine, an expected event and not an exception.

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
  title: [*Cost-per-Byte vs. Cost-per-FLOP at Scale*],
  [
    Two different cost dimensions matter differently when scaling out:
    - *Cost-per-byte (storage):* commodity disks make raw storage cheap, the dominant cost becomes replication and durability overhead.
    - *Cost-per-FLOP (compute):* commodity CPUs make raw compute cheap, the dominant cost becomes coordination and data movement.

    In both cases we can make an observation: at scale, the bottleneck is not the raw hardware cost but how well the system coordinates many cheap parts.
  ],
)

= #smallcaps("Foundations Of Distributed Storage")
What is a *Distributed File System (DFS)*? A #upper("DFS") presents a single, unified file system interface backed by storage spread across many machines.
- Files appear as if stored on one logical file system.
- In reality files are split, replicated, and distributed across a cluster of machines.
- The #upper("DFS") hides this complexity behind familiar file operations like `open, read, write, close`.

Our goal is a petabyte-scale storage that looks like a normal file system.

== #smallcaps("Design Goals")

*#smallcaps("Throughput vs. Latency.")* #h(1em) Big Data DFSs are optimized for a specific trade-off:
- *Throughput-Oriented:* maximize total data moved per second across the whole cluster.
- *Latency-Tolerant:* Individual operations may take longer than on a local disk.

This our choice, for example if we need to do batch analytics over petabytes we care more about the bandwidth and not a millisecond response time for any single request.

*#smallcaps("Huge Files, Sequential Access.")* #h(1em) Big Data DFSs are designed around a specific access pattern:
- Files are typically *huge*: gigabytes to terabytes per file.
- Access is predominantly *sequential*: read the whole file start to finish.
- Random small reads or writes are explicitly *not* the primary target workload.

With this assumption we can make every architectural decision that follows.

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
  title: [*Write-Once, Read-Many*],
  [
    Most big data DFSs assume a specific lifecycle for files:
    - A file is *written once*.
    - It is then *read many times* by different jobs.
    - In-place modification of existing file content is rare or disallowed.

    So the system does not need to support efficient arbitrary in-place updates.
  ],
)

*#smallcaps("The Block/Chunk Abstraction").* #h(1em) Rather than storing a file as one contigous unit, a DFS splits it into fixed-size *blocks* (or chunks):
- A large file becomes a sequence of same-size blocks.
- Each block is stored, managed and replicated independently.
- Different blocks of the same file can live in different machines.

This is the *most important* structural decision in distributed storage design. But *why fixed-size blocks?* Because fixing the block size simplifies the whole system:
- Simplified metadata: the system tracks block locations and not arbitrary byte ranges.
- Simplified load balancing: blocks are interchangeable units of work to place and move.
- Simplified replication: each block is replicated independently, uniformly.

But like most of the things in big-data nsystems, there is a trade-off:

#figure(
  caption: [Block Size Trade-offs],
  table(
    columns: (auto, auto, auto),
    inset: (x: 8pt, y: 5pt),
    align: (left, center, center),
    stroke: none,

    table.hline(stroke: 1.2pt),
    table.header(
      [*Block Size*], [*Pros*], [*Cons*],
    ),
    table.hline(stroke: 0.6pt),

    [*Small* (e.g., $4$ KB)], [Fine-grained, low waste for small files], [Huge metadata overhead at scale],
    [*Large* (e.g., $64 op(dash) 128$ MB)], [Low metadata overhead, efficient sequential I/O], [Wasteful for small files, coarser load balancing],

    table.hline(stroke: 1.2pt),
  ),
)

Usually, Big Data DFSs choose large blocks (tens to hundreds of MB), the opposite of traditional local file systems. Another important decision about metadata is if we want to separate them from the actual system that stores the data, we can obtain two main parts:
- *Metadata service:* namespace, directory structure, block-to-location mappings.
- *Data servers:* the actual block contents, stored on local disks

With this separation we can optimize each subsystem independently, metadata for fast lookups and data servers for raw I/O throughput.

If we decide to split them we need to make other decisions, we want a *single point of coordination*? Many DFS designs use a single coordination node for metadata, the pros are:
- Simple, globally consistent view of the namespace.
- No need for distributed consensus on every metadata change.
The cons are:
- Potential single point of failure.
- Potential scalability bottleneck if metadata operations grow too large.

*#smallcaps("Namespace Management")*. #h(1em) The metadata service maintains the *namespace*: the hierarchical structure of directories and files. It tracks file-to-block mappings (which blocks make which file), the block-to-location mappings (which server hold each block) and it is held primarly *in memory* for fast lookups.

The clients never read or write through the metadata servers, they only ask for *location information* and then they write directly on data servers:

#figure(
  caption: "Client Interaction Model",
  image("./img/image.png", width: 70%)
)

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
  title: [*Network Topology Awareness*],
  [
    Distributed storage systems are aware of *physical network topology*:
    - The machines are grouped into *racks* connected by top-of-racks switches.
    - Intra-rack bandwidth is typically much higher than inter-rack bandwidth.
    - Placement and scheduling decisions account for this hierarchy.

    This awereness is essential when we will talk about replica placement.
  ],
)

But why *replication is necessary?* In a single machine, RAID can protect against disk failure but at cluster scale this is insufficient:
- RAID protects against _disk failure_ not _machine, rack, or network_ failure.
- With thousands of machines, the expected number of failures at any moment is non-zero.
- The DFS itself must replicate data across machines (and racks) to survive these failures.

= #smallcaps("The Google File System (GFS)")
The GFS was designed for internal Google's workloads like storing and processing massive web crawl data, logs and index files; running on thousands of commodity machines where component failure is the norm. It is optimized for huge files, sequential reads and append-heavy writes. GFS is the direct architectural ancestors of HDFS which we will see later.

#figure(
  caption: "GFS Architecture Overview",
  image("./img/gfs.png", width: 80%)
)

As we can see in the image, one master coordinates and many chunkservers store and serve data directly to the clients.

*#smallcaps("The GFS Master")*. #h(1em) The master is the single metadata-managing node in a GFS cluster:
- Maintains the file system namespace (chunk mapping).
- Maintains the chunk location map (which chunkservers hold which chunks).
- Manages chunk lease assignment for writes.
- Coordinates chunk creation, replication and garbage collection.

All the master's metadata like the namespace tree, file-to-chunk mappings and chunk-to-chunkserver mappings are kept in memory for speed. In-memory access allows the master to handle metadata operations extremely fast. Chunk location information is not persisted, it is rebuilt by polling chunkservers at startup. We have another trade-off here: speed in exchange for a bounded total namespace size, limited by the Master memory.

Why GFS uses a *single Master?* For two main reasons:
- Drastically simplifies design, no distributed consensus needed for metadata changes.
- A single globally consistent view of chunk placement decisions.

But, as mentioned earlier, there are some risks, first of all the single point of failuer (mitigated by the faul tolerance) and then the potential bottleneck if metadata operation volume grows too large.

*#smallcaps("The GFS Chunkservers")*. #h(1em) The chunkserver are the workhorses of GFS, they store the actual chunk data as regular files on its local file system. They serve read/write requests for the chunks they hold, directly to the clients and they periodically report their chunk inventory to the Master via heartbeats. The GFS uses a *$64$ MB* chunksize, why so large? Because it reduces the number of chunks per file so, it reduces Master metadata size. Reduces the frequency of client-Master interactions and finally, encourages large, sustained, sequential data transfers per chunk. The downside of this choice is that small files waste a disproportionate fraction of a chunk but it is an acceptable trade-off given the GFS target workload.

Each chunk is replicated *$3$ times* across different chunkservers, this method provides durability against individual chunkserver/disk failure. The replicas are placed with rack-awareness and the replication factor is configurable per file, allowing more critical data to be replicated further.

#figure(
  caption: "Master-Chunkserver Interaction Flow",
  image("img/master-chunk.png", width: 80%)
)

The Heartbeats let the Master detect chunkserver liveness and inventory without storing persistent chunk-location metadata and also the Master piggybacks instructions on heartbeat responses (e.g., "replicate this chunk elsewhere").

== #smallcaps("GFS Read and Write Path")

#figure(
  caption: "GFS Read Path",
  image("img/readpath.png", width: 80%)
)

Observe that the Master is involved only in step $1$ and $2$ for the metadata, all bulk data flows directly between client and chunkserver. Let's see the Read Path step by step:
1. Client Computes the chunk index for the requested file offset.
2. Client asks the Master for the chunk handle and the list of chunkserver locations.
3. Master replies with chunk handle + locations.
4. Client contacts the nearest replica chunkserver directly.
5. Chunkserver streams the requested data directly to the client.

#figure(
  caption: "GFS Write Path",
  image("img/writepath.png", width: 80%)
)

The path fro writing data is:
1. Client asks Master for the chunkservers holding the chunk's replicas, including which one holds the current *lease*.
2. Client pushes data to all replicas in any order, which buffer it temporarily.
3. Client sends a write request to the primary replica.
4. The primary assigns a serial order to the write and forwards it to secondary replicas in that order.
5. Secondaries acknowledge and then the primary replies to the client once all replicas confirm.

Data data flow (push) and the control flow (write order) are deliberately decoupled for performance.

The GFS uses a *lease mechanism* to designate one replica as primary for a period of time:
- The *primary* replica decides the serial order of concurrent write/mutation requests.
- *Secondary* replicas simply apply mutations in the order dictated by the primary.
- This avoids needing a separate consensus protocol for every single write, ordering is delegated to one replica at a time.

#para[Mutation Order and Consistency in GFS] Because all replicas apply mutations in the same order, GFS achieves *consistency across replicas* so all replicas converge to the same chunk state. This consistency is a *relaxed consistency*: GFS does not guarantee strict POSIX semantics so concurrent writers may see "consistent but undefined" interleavings of data. GFS can split a big write into several smaller writes and interleave writes from a client with those from another client. This is an acceptable trade-off for performance.

#para[GFS Heartbeat Mechanism] The heartbeat serve multiple puposes in GFS beyond simple liveness detection:
- Chunkserver report which chunks they currently hold.
- The Master uses this to detect under-replicated chunks or over-replicated chunks.
- The Master issues replication/deletion commands piggybacked on heartbeat responses.

#para[Garbage Collection in GFS] The GFS does not immmediately reclaim space when a file is deleted. A _deleted_ file is renamed to a hidden name and kept for a few days. Actual chunk space is reclaimed later via a *lazy* garbage collection process during regulare Master/chunkserver communication. This is a simpler and more robust deletion and accidental deletions can be undone within the retention window it also prevent a synchronous cluster-wide operation for deletion.

== #smallcaps("Master Fault Tolerance")

#para[Operation Log & Checkpoints] We said that the Master keeps metadata in memory but it must survive crashes so:
- All namespace mutations are appended to a persistent operation log replicated to multiple machines.
- Periodically, the Master writes a checkpoint to avoid replaying an ever-growing log from scratch.
- On restart: load latest checkpoint, then replay the log entries since that checkpoint.

There are also some *Shadow Masters*, a read-only replicas of the Master's state:
- Shadow Masters continuously apply the same operation log to mirror the primary Master's state.
- They can serve read-only metadata queries, reducing load on the primary Master.
- They do not automatically take over write/coordination duties if the primary Master fails, that requires separate recovery/promotion.

#box("GFS Limitations" , [
  The single-Master design is simple but introduces known limitations:
  - Metadata Scalability: the entire namespace must fit in one machine's memory.
  - Master as a bottleneck: very high rates of metadata operations can overwhelm a single Master.
  - Failover is not instantaneous: recovering from a Master crash takes time, even with checkpoints and logs.

  All those limitations motivate later architectural evolutions like _HDFS Federation_.
])

= #smallcaps("Data Locality & Replication Strategy")