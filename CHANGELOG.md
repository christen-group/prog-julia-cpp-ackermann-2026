# Changelog

## [Unreleased]

- `Benchmarks-12-26/`: benchmark code and recorded results for the paper *Bounds Checking, Loop Structure, and Algorithm Design in Julia and C++* (Julia variants A–E, C++ index and range-for loops with `operator[]` and `.at()`, ten runs per variant including the baseline, `--check-bounds=yes` cross-check, scaling study up to 1,000,000 workers).
- README: description of the new folder and how to run it.

## [1.0.0] - 2026-12-20

Initial release accompanying the bachelor's thesis *Programming Language Considerations for Agent-Based Economic Modelling* (FHNW, 2026).

- Julia and C++ implementations of the labour-market ABM: first prototype, original O(F·W) algorithm, original algorithm with HTML plotting, and redesigned algorithm.
- Bounds-checking overhead benchmark (Julia: default, `@inbounds`, `@inbounds` + `@simd`; C++: `operator[]` vs. `.at()`, index vs. range-for loops).
- Recorded results (`results.md`) and generated HTML reports.
- README, MIT license, and citation metadata.
