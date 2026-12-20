# Changelog

## [1.0.0] - 2026-12-20

Initial release accompanying the bachelor's thesis *Programming Language Considerations for Agent-Based Economic Modelling* (FHNW, 2026).

- Julia and C++ implementations of the labour-market ABM: first prototype, original O(F·W) algorithm, original algorithm with HTML plotting, and redesigned algorithm.
- Bounds-checking overhead benchmark (Julia: default, `@inbounds`, `@inbounds` + `@simd`; C++: `operator[]` vs. `.at()`, index vs. range-for loops).
- Recorded results (`results.md`) and generated HTML reports.
- README, MIT license, and citation metadata.
