# Benchmarks for the paper (December 2026)

Benchmark code and recorded results for the paper

> Mael Ackermann and Patrik Christen. *Bounds Checking, Loop Structure, and Algorithm Design in Julia and C++.* Manuscript in preparation for *The Art, Science, and Engineering of Programming*.

This folder extends the thesis benchmarks in `../Benchmarks-11-26/`. It adds two Julia variants with range-style loops (D and E), C++ index loops structured identically to the Julia version, ten measured runs of every variant including the baseline, the `--check-bounds=yes` cross-check, and larger populations for a scaling study. One script builds and runs everything and writes all raw times and summaries.

## Contents

| File / folder | Content |
|---|---|
| `labour_model.jl` | Julia: baseline and redesigned variants A–E (see below), deterministic initialisation taken from `../Labor_ABM_opt/optimised_labour_abm.jl` |
| `labour_model.cpp` | C++: baseline, index loops and range-for loops in one file; compiled once with `operator[]` (unchecked) and once with `-DCHECKED`, which uses `.at()` for every indexed access |
| `run_benchmarks.jl` | Builds the C++ program, writes one shared initial population per size, runs every variant, and writes the results |
| `results/` | Full run used in the paper (recorded 18 December 2026) |
| `results_quick/` | Short test run made before the full run (fewer repetitions; not used in the paper) |

All arrays are `std::vector` in C++ and `Vector` in Julia, with the same element types (32-bit integers for firm IDs and indices, 64-bit floating-point numbers otherwise). Both languages read the same initial population, written by the Julia initialisation, so their inputs are identical.

### Variants of the redesigned algorithm

| Variant | Loops | Bounds checks |
|---|---|---|
| Julia A | index | per access (Julia default) |
| Julia B | index | `@inbounds`, with up-front validation |
| Julia C | index | as B, plus `@simd` on the decay loop |
| Julia D | range-style (`for i in view(uidx, 1:nu)`) | `@inbounds`, with up-front validation |
| Julia E | range-style | per access (Julia default) |
| C++ index | index, identical to Julia | `operator[]` (none) or `.at()` (per access) |
| C++ range-for | range-based `for` | `operator[]` (none) or `.at()` (per access) |

## Running

Requirements: Julia 1.12 (no packages needed) and `clang++` and `lld` on the `PATH` (for example from LLVM for Windows).

```bash
julia run_benchmarks.jl --quick   # short test, writes results_quick/
julia run_benchmarks.jl           # full run (about one hour), writes results/
```

The script compiles the C++ code with

```bash
clang++ -std=c++17 -O2 -march=native -mtune=native -flto -fuse-ld=lld -fno-math-errno            labour_model.cpp -o build/labour_model_unchecked
clang++ -std=c++17 -O2 -march=native -mtune=native -flto -fuse-ld=lld -fno-math-errno -DCHECKED  labour_model.cpp -o build/labour_model_checked
```

runs every variant once as a warm-up and ten times measured at 100,000 workers and 2,000 firms (110 steps), repeats Julia A, B and C with `julia --check-bounds=yes`, and runs Julia A, B, D and both unchecked C++ versions five times each at 250,000, 500,000 and 1,000,000 workers (firms = workers/50). Run it single-threaded on an otherwise idle machine.

A new run overwrites the files in `results/`, so copy the recorded results elsewhere first if you want to compare.

## Recorded results

| File | Content |
|---|---|
| `raw_runtimes.csv` | Every measured run: language, variant, loop style, bounds checks, workers, firms, steps, repetition, seconds, final outcomes |
| `summary_runtimes.csv` | Number of runs, median, minimum, quartiles and median per step for each variant and size |
| `raw_checkbounds_yes.csv`, `summary_checkbounds_yes.csv` | The same for the `--check-bounds=yes` runs |
| `outcome_check.txt` | Final unemployment, active labour and average reservation wage of every variant, to confirm identical outcomes |
| `system_info.txt` | Julia and Clang versions, compiler target, flags, CPU, memory and Windows power plan |
| `log.txt`, `log_checkbounds.txt` | Progress logs of the run |

Machine: Intel Core i7-7700K, 64 GB, Windows 11; Julia 1.12.6 (LLVM 18.1.7, one thread); Clang 22.1.8 (target `x86_64-pc-windows-msvc`); Windows power plan Balanced, frequency scaling and turbo boost at their defaults. User-specific parts of file paths in the logs were replaced by `<user>`.
