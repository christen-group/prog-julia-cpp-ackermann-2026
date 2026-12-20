# Runs every benchmark of the paper and writes all results to ./results/.
#
#   julia run_benchmarks.jl            full run (about 1 hour)
#   julia run_benchmarks.jl --quick    5-minute smoke test with small sizes
#
# Requirements: Julia (1.12 recommended) and clang++ on the PATH
# (on Windows: LLVM for Windows, which includes clang++ and lld).
# No Julia packages are needed.

using Printf, Statistics, Dates, InteractiveUtils

include(joinpath(@__DIR__, "labour_model.jl"))
using .LabourModel

const QUICK = "--quick" in ARGS
const CHECKBOUNDS_CHILD = "--checkbounds-child" in ARGS
const HERE = @__DIR__
const OUT = joinpath(HERE, QUICK ? "results_quick" : "results")
const BUILD = joinpath(HERE, "build")
mkpath(OUT); mkpath(BUILD)

const EXE = Sys.iswindows() ? ".exe" : ""
const CXX = get(ENV, "CXX", "clang++")
const CXXFLAGS = ["-std=c++17", "-O2", "-march=native", "-mtune=native", "-flto", "-fuse-ld=lld", "-fno-math-errno"]

# Main configuration of the paper and the scaling sizes
const MAIN = QUICK ? (W = 20_000, F = 400, steps = 30) : (W = 100_000, F = 2_000, steps = 110)
const REPS = QUICK ? 3 : 10
const SCALING_W = QUICK ? [40_000] : [250_000, 500_000, 1_000_000]
const SCALING_REPS = QUICK ? 2 : 5

# ---------------------------------------------------------------------------
logio = open(joinpath(OUT, CHECKBOUNDS_CHILD ? "log_checkbounds.txt" : "log.txt"), "a")
function say(msg)
    line = "[" * Dates.format(now(), "HH:MM:SS") * "] " * msg
    println(line); println(logio, line); flush(logio)
end

function init_file(W, F)
    path = joinpath(BUILD, "init_W$(W)_F$(F).bin")
    isfile(path) || write_population(path, init_population(W, F))
    return path
end

const RAW_HEADER = "language,variant,loops,bounds_checks,W,F,steps,rep,seconds,final_unemployment,final_active_labour,final_avg_res_wage,julia_check_bounds_flag\n"
function append_raw(file, rows)
    path = joinpath(OUT, file)
    newfile = !isfile(path)
    open(path, "a") do io
        newfile && write(io, RAW_HEADER)
        for r in rows
            println(io, join(r, ","))
        end
    end
end

# --- Julia --------------------------------------------------------------------
const JULIA_META = Dict(
    :baseline => ("baseline", "per access"),
    :A => ("index", "per access"), :B => ("index", "up-front only"),
    :C => ("index+simd", "up-front only"), :D => ("range", "up-front only"),
    :E => ("range", "per access"))

function run_julia(variant, W, F, steps, reps; file = "raw_runtimes.csv", flag = "default")
    init = init_population(W, F)
    simulate(variant, copy(init), steps)               # full-size warm-up (JIT)
    rows = Any[]
    for r in 1:reps
        p = copy(init)
        GC.gc()
        t0 = time_ns()
        m = simulate(variant, p, steps)
        t = (time_ns() - t0) / 1e9
        loops, checks = JULIA_META[variant]
        push!(rows, ("Julia", string(variant), loops, checks, W, F, steps, r, @sprintf("%.9f", t),
                     repr(m.unemp[end]), repr(m.active[end]), repr(m.avgrw[end]), flag))
    end
    append_raw(file, rows)
    say(@sprintf("Julia %-8s W=%-9d median %.3f s", variant, W, median(parse.(Float64, getindex.(rows, 9)))))
end

# --- C++ ----------------------------------------------------------------------
function build_cpp()
    src = joinpath(HERE, "labour_model.cpp")
    for (name, extra) in (("labour_model_unchecked", String[]), ("labour_model_checked", ["-DCHECKED"]))
        exe = joinpath(BUILD, name * EXE)
        cmd = `$CXX $CXXFLAGS $extra -o $exe $src`
        say("compiling: " * join(cmd.exec, " "))
        ok = success(pipeline(cmd; stdout = logio, stderr = logio))
        if !ok
            # Fall back without lld/LTO if the linker is missing; recorded in the log.
            flags = filter(f -> !(f in ("-flto", "-fuse-ld=lld")), CXXFLAGS)
            cmd = `$CXX $flags $extra -o $exe $src`
            say("lld/LTO not available, retrying: " * join(cmd.exec, " "))
            run(pipeline(cmd; stdout = logio, stderr = logio))
        end
    end
end

function run_cpp(variant, checked, W, F, steps, reps)
    exe = joinpath(BUILD, (checked ? "labour_model_checked" : "labour_model_unchecked") * EXE)
    out = read(`$exe $variant $(init_file(W, F)) $steps $reps 1`, String)
    rows = Any[]
    for line in split(strip(out), '\n')
        r, t, u, a, w = split(line, ',')
        push!(rows, ("C++", variant, variant == "range" ? "range-for" : "index",
                     checked ? "per access (.at)" : (variant == "baseline" ? "none" : "up-front only"),
                     W, F, steps, r, t, u, a, w, "n/a"))
    end
    append_raw("raw_runtimes.csv", rows)
    say(@sprintf("C++   %-8s %-9s W=%-9d median %.3f s", variant, checked ? "checked" : "unchecked",
                 W, median(parse.(Float64, getindex.(rows, 9)))))
end

# --- Summary ------------------------------------------------------------------
function summarise(file)
    lines = readlines(joinpath(OUT, file))
    hdr = split(lines[1], ','); rows = [split(l, ',') for l in lines[2:end]]
    col(n) = findfirst(==(n), hdr)
    groups = Dict{Tuple,Vector{Float64}}()
    for r in rows
        key = (r[col("language")], r[col("variant")], r[col("bounds_checks")], r[col("W")], r[col("F")],
               r[col("steps")], r[col("julia_check_bounds_flag")])
        push!(get!(groups, key, Float64[]), parse(Float64, r[col("seconds")]))
    end
    open(joinpath(OUT, replace(file, "raw_" => "summary_")), "w") do io
        println(io, "language,variant,bounds_checks,W,F,steps,julia_check_bounds_flag,n,median_s,min_s,q1_s,q3_s,median_s_per_step")
        for k in sort(collect(keys(groups)))
            v = groups[k]
            println(io, join(k, ","), ",", length(v), ",", @sprintf("%.6f,%.6f,%.6f,%.6f,%.9f",
                median(v), minimum(v), quantile(v, 0.25), quantile(v, 0.75), median(v) / parse(Int, k[6])))
        end
    end
end

# Checks that all variants give the same final outcomes for each size.
function check_outcomes()
    lines = readlines(joinpath(OUT, "raw_runtimes.csv"))
    hdr = split(lines[1], ','); col(n) = findfirst(==(n), hdr)
    seen = Dict{String,Set{Tuple}}()
    for l in lines[2:end]
        r = split(l, ',')
        push!(get!(seen, r[col("W")], Set{Tuple}()),
              (r[col("language")], r[col("final_unemployment")], r[col("final_active_labour")], r[col("final_avg_res_wage")]))
    end
    open(joinpath(OUT, "outcome_check.txt"), "w") do io
        for W in sort(collect(keys(seen)); by = x -> parse(Int, x))
            println(io, "W = $W: distinct final outcomes (language, unemployment, active labour, avg res. wage):")
            for t in sort([join(t, "  ") for t in seen[W]]); println(io, "  ", t); end
        end
    end
    say("outcome check written to outcome_check.txt")
end

function system_info()
    open(joinpath(OUT, "system_info.txt"), "w") do io
        println(io, "date: ", now())
        println(io, "init placeholder still in use: ", LabourModel.INIT_IS_PLACEHOLDER)
        println(io, "quick mode: ", QUICK)
        println(io, "\n--- Julia versioninfo ---"); versioninfo(io; verbose = false)
        println(io, "threads: ", Threads.nthreads())
        println(io, "\n--- CPU ---"); println(io, Sys.cpu_info()[1].model, " x ", length(Sys.cpu_info()))
        println(io, "total memory (GB): ", round(Sys.total_memory() / 2^30; digits = 1))
        println(io, "\n--- C++ compiler ---")
        try println(io, read(`$CXX --version`, String)) catch e println(io, "error: ", e) end
        println(io, "flags: ", join(CXXFLAGS, " "))
        if Sys.iswindows()
            println(io, "\n--- Windows power plan ---")
            try println(io, read(`powercfg /getactivescheme`, String)) catch e println(io, "error: ", e) end
        end
    end
end

# ---------------------------------------------------------------------------
if CHECKBOUNDS_CHILD
    # Plausibility check: julia --check-bounds=yes forces checks inside @inbounds.
    for v in (:A, :B, :C)
        run_julia(v, MAIN.W, MAIN.F, MAIN.steps, QUICK ? 2 : 5; file = "raw_checkbounds_yes.csv", flag = "yes")
    end
    summarise("raw_checkbounds_yes.csv")
    exit(0)
end

isfile(joinpath(OUT, "raw_runtimes.csv")) && error("$(OUT) already contains results; rename or delete it first.")
LabourModel.INIT_IS_PLACEHOLDER && say("WARNING: the placeholder initialisation is still in use (see labour_model.jl).")
system_info()
build_cpp()
W, F, S = MAIN.W, MAIN.F, MAIN.steps

say("=== 1. Main configuration: baseline and all redesigned variants ===")
for v in (:baseline, :A, :B, :C, :D, :E)
    run_julia(v, W, F, S, REPS)
end
run_cpp("baseline", false, W, F, S, REPS)
for checked in (false, true), v in ("index", "range")
    run_cpp(v, checked, W, F, S, REPS)
end

say("=== 2. Plausibility check with julia --check-bounds=yes ===")
run(`$(Base.julia_cmd()) --check-bounds=yes $(joinpath(HERE, "run_benchmarks.jl")) --checkbounds-child $(QUICK ? "--quick" : "")`)

say("=== 3. Scaling (F = W/50) ===")
for Ws in SCALING_W
    Fs = Ws ÷ 50
    for v in (:A, :B, :D)
        run_julia(v, Ws, Fs, S, SCALING_REPS)
    end
    for v in ("index", "range")
        run_cpp(v, false, Ws, Fs, S, SCALING_REPS)
    end
end

summarise("raw_runtimes.csv")
check_outcomes()
say("DONE. Please zip the folder $(OUT) and send it back.")
