# Resolution benchmark

Run `cmake -Dcount=250 -P benchmark/Run.cmake` from the checkout.
The benchmark creates a disposable workspace with independent identities for
one pinned header. It performs four additional lookups per identity, configures
again, and launches two more clean configurations against a second shared cache.
It measures source file payload bytes, excluding filesystem metadata.

Three Linux runs with CMake 4.5.1 and 250 packages gave the following ranges.

| Measurement | Range |
| --- | --- |
| Clean configuration | 466–477 ms |
| Warm configuration | 411–436 ms |
| Repeated lookup | 212–225 µs |
| Concurrent pair | 1484–1489 ms |
| Source payload per private build | 960,000 bytes |
| Shared payload | 3,840 bytes in one entry |

CI checks the entry count and copy sizes exactly. On Linux it also uses
`-Dmax_ms=5000 -Dmax_us=2500`, roughly ten times the local measurements to
allow for runner variability. Use multiple runs on the same machine for
optimization comparisons. These numbers cover header lookup and copying.
Compiled dependencies and network fetches have separate costs.

## Candidate search

Run `cmake -Dcount=32 -Dmax_ms=5000 -P benchmark/Solver.cmake` to measure
32 independent two-release collections sharing a fixed dependency.
The first choice must fail each time. The benchmark checks exactly 64
attempts. The elapsed time covers selection and binding.

On Linux with CMake 4.5.1 the initial run took 1092 ms. Three runs with
compatibility result caching took 416–421 ms. The 5000 ms CI ceiling leaves
room for slower runners. This workload measures repeated compatibility
checks. Dense graphs and late conflicts can require more search.
