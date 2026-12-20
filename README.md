# Programming Language Considerations for Agent-Based Economic Modelling: Julia and C++ Benchmarks

Simulation code, benchmark scripts, and recorded results for a synthetic labour-market agent-based model (ABM), implemented in Julia and C++.

This repository is the software companion to Mael Ackermann's bachelor's thesis:

> **Programming Language Considerations for Agent-Based Economic Modelling**  
> Mael Ackermann (2026). Bachelor's thesis, Business Information Technology, FHNW University of Applied Sciences and Arts Northwestern Switzerland. Supervisor: Patrik Christen.  
> https://studierendenprojekte.wirtschaft.fhnw.ch/view/4899

---

## Overview

The thesis evaluates Python, Julia, and C++ for high-performance agent-based economic modelling. This repository contains the Julia and C++ implementations of the labour-market ABM used for the benchmarks.

**The model.** Workers have an employer (or are unemployed), a reservation wage, and a productivity. Firms have a desired labour level and an offered wage. Each timestep has three phases:

1. **Firing:** firms whose current labour exceeds their desired labour lay off workers; a laid-off worker's reservation wage falls by 10% (floor 10.0).
2. **Hiring:** firms below their desired labour hire unemployed workers whose reservation wage is at or below the offered wage (at most 10 hires per firm and timestep); a hired worker's reservation wage becomes 105% of the offered wage.
3. **Wage decay:** the reservation wage of every remaining unemployed worker falls by 2% (floor 10.0).

The model is inspired by Axtell & Farmer (2025) and by the Oxford INET [macro-main](https://github.com/INET-Complexity/macro-main) model. All benchmarks use 100,000 workers, 2,000 firms, and 110 timesteps with a deterministic initial population, so Julia and C++ start from identical data and produce the same final outcomes.

**Implementations.**

- **`First_Prototype/`:** first Julia prototype with a randomly generated population.
- **`Labor_ABM_orig/`:** original algorithm in Julia and C++. Firing and hiring scan all workers for every firm, so the cost of one step grows with firms × workers (O(F·W)).
- **`Labor_ABM_orig_plotting/`:** the original algorithm with per-step metrics and an interactive HTML report (Plotly) of the simulation results.
- **`Labor_ABM_opt/`:** redesigned algorithm. Firing runs in a single pass over the workers, and hiring and wage decay iterate only over the gathered unemployed workers. The Julia version uses `@inbounds` with up-front input validation and `@simd`.
- **`Benchmarks-11-26/`:** bounds-checking overhead benchmark for the redesigned algorithm: default checks, `@inbounds`, and `@inbounds` + `@simd` in Julia; `operator[]` vs. `.at()` and index vs. range-for loops in C++. Each variant gets one full-size warm-up and 10 timed runs, and the median, minimum, and maximum are reported.
- **`Benchmarks-12-26/`:** extended benchmark for the paper *Bounds Checking, Loop Structure, and Algorithm Design in Julia and C++* (Ackermann and Christen, in preparation): Julia variants A–E including range-style loops, C++ index loops identical to the Julia version, ten runs of every variant including the baseline, and a scaling study up to 1,000,000 workers. One script runs everything; the recorded results are included. See `Benchmarks-12-26/README.md`.

---

## Recorded Results

Single-run timings from the `results.md` files (100,000 workers, 2,000 firms, 110 steps; Intel Core i7-7700K, Windows 11):

| Implementation | Julia | C++ |
|---|---:|---:|
| First prototype (random population) | 10.0 s | – |
| Original algorithm, O(F·W) | 3.54 s | 3.36 s |
| Original algorithm with plotting | 3.40 s | 3.48 s |
| Redesigned algorithm | 0.77 s | 0.63 s |

All deterministic implementations reach the same final state: unemployment rate 8.68%, average reservation wage 53.79 (employed) and 10.34 (unemployed), about 91,372 active labour units against a desired labour demand of 90,000.

---

## Repository Structure

```text
prog-julia-cpp-ackermann-2026/
├── CITATION.cff                              # Citation metadata
├── CHANGELOG.md                              # Release history
├── LICENSE                                   # MIT License
├── README.md                                 # Documentation and reproduction guide
├── .gitignore                                # Excludes build artefacts and editor files
├── First_Prototype/
│   ├── prototype_labour_abm.jl               # First Julia prototype (random initial population)
│   └── results.md
├── Labor_ABM_orig/
│   ├── original_labour_abm.jl                # Original O(F·W) algorithm, Julia
│   ├── original_labour_abm.cpp               # Original O(F·W) algorithm, C++
│   └── results.md
├── Labor_ABM_orig_plotting/
│   ├── original_labour_abm_w_plotting.jl     # Original algorithm with per-step metrics and HTML report
│   ├── original_labour_abm_w_plotting.cpp
│   ├── simulation_results_julia.html         # Generated report (Julia)
│   ├── simulation_results_cpp.html           # Generated report (C++)
│   └── results.md
├── Labor_ABM_opt/
│   ├── optimised_labour_abm.jl               # Redesigned algorithm, Julia (@inbounds + @simd)
│   ├── optimised_labour_abm.cpp              # Redesigned algorithm, C++
│   └── results.md
├── Benchmarks-11-26/
│   ├── bounds_check_benchmark.jl             # Julia variants: default, @inbounds, @inbounds + @simd
│   └── bounds_check_benchmark.cpp            # C++ variants: [] vs .at(), index vs range-for
└── Benchmarks-12-26/                         # Benchmarks for the paper (see its README)
    ├── README.md
    ├── labour_model.jl                       # Julia: baseline and variants A–E
    ├── labour_model.cpp                      # C++: baseline, index and range-for; [] or .at()
    ├── run_benchmarks.jl                     # Builds and runs everything, writes results/
    ├── results/                              # Recorded full run used in the paper
    └── results_quick/                        # Recorded short test run
```

---

## Reproducing the Results

### 1. Requirements

- **Julia 1.12** (results recorded with 1.12.6). Only standard libraries are used (`Random`, `Statistics`, `Printf`), so no packages need to be installed.
- **Clang/LLVM** with `clang++` and `lld` on the `PATH` (e.g. [LLVM for Windows](https://releases.llvm.org/)).
- Run benchmarks single-threaded on an otherwise idle machine with a high-performance power setting.

### 2. Julia

From the repository root:

```bash
julia First_Prototype/prototype_labour_abm.jl
julia Labor_ABM_orig/original_labour_abm.jl
julia Labor_ABM_orig_plotting/original_labour_abm_w_plotting.jl
julia Labor_ABM_opt/optimised_labour_abm.jl
```

### 3. C++

All C++ programs are compiled with the same flags:

```bash
clang++ -O2 -march=native -mtune=native -flto -fuse-ld=lld -fno-math-errno Labor_ABM_orig/original_labour_abm.cpp -o original_labour_abm.exe
clang++ -O2 -march=native -mtune=native -flto -fuse-ld=lld -fno-math-errno Labor_ABM_orig_plotting/original_labour_abm_w_plotting.cpp -o original_labour_abm_w_plotting.exe
clang++ -O2 -march=native -mtune=native -flto -fuse-ld=lld -fno-math-errno Labor_ABM_opt/optimised_labour_abm.cpp -o optimised_labour_abm.exe
```

### 4. Bounds-checking benchmark (`Benchmarks-11-26/`)

```bash
# Julia: default checks, @inbounds, @inbounds + @simd
julia Benchmarks-11-26/bounds_check_benchmark.jl

# Cross-check that forces bounds checks everywhere (ignores every @inbounds)
julia --check-bounds=yes Benchmarks-11-26/bounds_check_benchmark.jl
```

The four C++ variants are selected with compile-time switches (`-DCHECKED` uses `.at()`, `-DINDEX_LOOPS` uses index loops instead of range-for):

```bash
clang++ -O2 -march=native -mtune=native -flto -fuse-ld=lld -fno-math-errno                          Benchmarks-11-26/bounds_check_benchmark.cpp -o bench_rf_unchecked.exe
clang++ -O2 -march=native -mtune=native -flto -fuse-ld=lld -fno-math-errno -DCHECKED                Benchmarks-11-26/bounds_check_benchmark.cpp -o bench_rf_checked.exe
clang++ -O2 -march=native -mtune=native -flto -fuse-ld=lld -fno-math-errno -DINDEX_LOOPS            Benchmarks-11-26/bounds_check_benchmark.cpp -o bench_idx_unchecked.exe
clang++ -O2 -march=native -mtune=native -flto -fuse-ld=lld -fno-math-errno -DINDEX_LOOPS -DCHECKED  Benchmarks-11-26/bounds_check_benchmark.cpp -o bench_idx_checked.exe
```

### 5. Paper benchmarks (`Benchmarks-12-26/`)

```bash
cd Benchmarks-12-26
julia run_benchmarks.jl --quick   # short test
julia run_benchmarks.jl           # full run, about one hour
```

The script compiles the C++ code itself (with `-std=c++17` and the flags above) and writes all raw times and summaries to `results/`. Details are in `Benchmarks-12-26/README.md`.

---

## References

1. Axtell, R. L., & Farmer, J. D. (2025). Agent-Based Modeling in Economics and Finance: Past, Present, and Future. *Journal of Economic Literature*, 63(1), 197–287. https://doi.org/10.1257/jel.20221319
2. INET Oxford macromodel (macro-main): https://github.com/INET-Complexity/macro-main

---

## License & Citation

This code is released under the **MIT License** (see `LICENSE`). If you use these materials, please cite the bachelor's thesis (see `CITATION.cff`).
